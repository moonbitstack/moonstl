///|
priv struct IndexHook[Row] {
  check_insert : (@seq.SlotKey[Row]?, Row) -> Bool
  apply_insert : (@seq.SlotKey[Row], Row) -> Unit
  apply_remove : (@seq.SlotKey[Row], Row) -> Unit
  apply_clear : () -> Unit
}

///|
fn[Row] slot_eq(a : @seq.SlotKey[Row], b : @seq.SlotKey[Row]) -> Bool {
  a.index == b.index && a.generation == b.generation
}

///|
fn[Row] slot_cmp(a : @seq.SlotKey[Row], b : @seq.SlotKey[Row]) -> Int32 {
  let c = a.index.compare(b.index)
  if c != 0 {
    c
  } else {
    a.generation.compare(b.generation)
  }
}

///|
/// In-memory multi-index table modeled after `Boost.MultiIndex`.
///
/// Primary rows live in a generational `@seq.SlotMap[Row]`. Callers can attach
/// arbitrary unique hash indices (`add_unique_index`), non-unique multi-hash
/// indices (`add_hash_index`), and ordered range indices (`add_ordered_index`).
/// Every `insert` and `modify` validates all unique constraints in phase 1
/// before mutating primary storage or any secondary index, guaranteeing atomic
/// rollback (`@spec.Refused::DuplicateValue`) with zero partial updates.
struct MultiIndexTable[Row] {
  rows : @seq.SlotMap[Row]
  hooks : Array[IndexHook[Row]]
  seed : Int32
}

///|
/// Creates an empty multi-index table.
pub fn[Row] MultiIndexTable::new(
  capacity~ : Int32 = 0,
  hash_seed~ : Int32 = @spec.hash_seed(),
) -> MultiIndexTable[Row] {
  { rows: @seq.SlotMap::new(capacity~), hooks: [], seed: hash_seed, }
}

///|
/// Number of live rows in the table.
pub fn[Row] MultiIndexTable::length(self : MultiIndexTable[Row]) -> Int32 {
  self.rows.length()
}

///|
/// Whether the table holds no rows.
pub fn[Row] MultiIndexTable::is_empty(self : MultiIndexTable[Row]) -> Bool {
  self.rows.is_empty()
}

///|
/// Fetches the row identified by primary handle `pk`, or `None` if removed.
pub fn[Row] MultiIndexTable::get(
  self : MultiIndexTable[Row],
  pk : @seq.SlotKey[Row],
) -> Row? {
  self.rows.get(pk)
}

///|
/// Inserts `row` atomically across primary storage and every attached index.
/// Raises `@spec.Refused::DuplicateValue` without mutating any index if any
/// unique index rejects `row`.
pub fn[Row] MultiIndexTable::insert(
  self : MultiIndexTable[Row],
  row : Row,
) -> @seq.SlotKey[Row] raise @spec.Refused {
  for h in self.hooks {
    if !(h.check_insert)(None, row) {
      raise @spec.Refused::DuplicateValue
    }
  }
  let pk = self.rows.insert(row)
  for h in self.hooks {
    (h.apply_insert)(pk, row)
  }
  pk
}

///|
/// Atomically replaces the row at `pk` with `updated`, updating all indices.
/// Returns `false` if `pk` is stale. Raises `@spec.Refused::DuplicateValue`
/// with zero mutations if any unique index would collide with another row.
pub fn[Row] MultiIndexTable::modify(
  self : MultiIndexTable[Row],
  pk : @seq.SlotKey[Row],
  updated : Row,
) -> Bool raise @spec.Refused {
  match self.rows.get(pk) {
    None => false
    Some(old) => {
      for h in self.hooks {
        if !(h.check_insert)(Some(pk), updated) {
          raise @spec.Refused::DuplicateValue
        }
      }
      for h in self.hooks {
        (h.apply_remove)(pk, old)
      }
      ignore(self.rows.set(pk, updated))
      for h in self.hooks {
        (h.apply_insert)(pk, updated)
      }
      true
    }
  }
}

///|
/// Removes the row at `pk` from primary storage and all attached indices.
pub fn[Row] MultiIndexTable::remove(
  self : MultiIndexTable[Row],
  pk : @seq.SlotKey[Row],
) -> Row? {
  match self.rows.remove(pk) {
    None => None
    Some(old) => {
      for h in self.hooks {
        (h.apply_remove)(pk, old)
      }
      Some(old)
    }
  }
}

///|
/// Clears all rows and all attached secondary indices.
pub fn[Row] MultiIndexTable::clear(self : MultiIndexTable[Row]) -> Unit {
  self.rows.clear()
  for h in self.hooks {
    (h.apply_clear)()
  }
}

///|
/// Iterates `(primary_key, row)` pairs in slot order.
pub fn[Row] MultiIndexTable::iter(
  self : MultiIndexTable[Row],
) -> Iter[(@seq.SlotKey[Row], Row)] {
  let out : Array[(@seq.SlotKey[Row], Row)] = []
  for pk in self.rows.keys() {
    match self.rows.get(pk) {
      Some(r) => out.push((pk, r))
      None => ()
    }
  }
  out.iter()
}

///|
/// Attaches a unique hash index extracted by `extract`. Validates all existing
/// rows first, raising `@spec.Refused::DuplicateValue` if duplicates exist.
pub fn[Row, K : Hash + Eq] MultiIndexTable::add_unique_index(
  self : MultiIndexTable[Row],
  extract : (Row) -> K,
) -> UniqueIndex[Row, K] raise @spec.Refused {
  let by_key : IndexMap[K, @seq.SlotKey[Row]] = IndexMap::new(
    capacity=self.rows.length(),
    hash_seed=self.seed,
  )
  for pk in self.rows.keys() {
    match self.rows.get(pk) {
      Some(row) => {
        let k = extract(row)
        if by_key.contains(k) {
          raise @spec.Refused::DuplicateValue
        }
        ignore(by_key.set(k, pk))
      }
      None => ()
    }
  }
  self.hooks.push({
    check_insert: fn(replacing, row) {
      let k = extract(row)
      match by_key.get(k) {
        None => true
        Some(existing) =>
          match replacing {
            Some(pk) => slot_eq(existing, pk)
            None => false
          }
      }
    },
    apply_insert: fn(pk, row) { ignore(by_key.set(extract(row), pk)) },
    apply_remove: fn(_, row) { ignore(by_key.remove(extract(row))) },
    apply_clear: fn() { by_key.clear() },
  })
  { table: self, by_key, }
}

///|
fn[Row, K : Hash + Eq] hash_idx_insert(
  idx : HashIndex[Row, K],
  key : K,
  pk : @seq.SlotKey[Row],
) -> Unit {
  match idx.by_key.get(key) {
    Some(bucket) => bucket.push(pk)
    None => ignore(idx.by_key.set(key, [pk]))
  }
  idx.total = idx.total + 1
}

///|
fn[Row, K : Hash + Eq] hash_idx_remove(
  idx : HashIndex[Row, K],
  key : K,
  pk : @seq.SlotKey[Row],
) -> Unit {
  match idx.by_key.get(key) {
    Some(bucket) => {
      for i in 0..<bucket.length() {
        if slot_eq(bucket[i], pk) {
          ignore(bucket.remove(i))
          idx.total = idx.total - 1
          break
        }
      }
      if bucket.is_empty() {
        ignore(idx.by_key.remove(key))
      }
    }
    None => ()
  }
}

///|
/// Attaches a non-unique multi-hash index extracted by `extract`.
pub fn[Row, K : Hash + Eq] MultiIndexTable::add_hash_index(
  self : MultiIndexTable[Row],
  extract : (Row) -> K,
) -> HashIndex[Row, K] {
  let idx : HashIndex[Row, K] = {
    table: self,
    by_key: IndexMap::new(capacity=self.rows.length(), hash_seed=self.seed),
    total: 0,
  }
  for pk in self.rows.keys() {
    match self.rows.get(pk) {
      Some(row) => hash_idx_insert(idx, extract(row), pk)
      None => ()
    }
  }
  self.hooks.push({
    check_insert: fn(_, _) { true },
    apply_insert: fn(pk, row) { hash_idx_insert(idx, extract(row), pk) },
    apply_remove: fn(pk, row) { hash_idx_remove(idx, extract(row), pk) },
    apply_clear: fn() {
      idx.by_key.clear()
      idx.total = 0
    },
  })
  idx
}

///|
fn[Row, K : Compare] ordered_pos(
  entries : Array[(K, @seq.SlotKey[Row])],
  key : K,
) -> Int32 {
  let mut lo = 0
  let mut hi = entries.length()
  while lo < hi {
    let mid = (lo + hi) / 2
    if entries[mid].0.compare(key) < 0 {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  lo
}

///|
fn[Row, K : Compare] ordered_insert_entry(
  entries : Array[(K, @seq.SlotKey[Row])],
  key : K,
  pk : @seq.SlotKey[Row],
) -> Unit {
  let mut lo = 0
  let mut hi = entries.length()
  while lo < hi {
    let mid = (lo + hi) / 2
    let c = entries[mid].0.compare(key)
    let ord = if c != 0 { c } else { slot_cmp(entries[mid].1, pk) }
    if ord < 0 {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  entries.insert(lo, (key, pk))
}

///|
/// Attaches an ordered secondary index supporting inclusive `[start, end]`
/// range queries.
pub fn[Row, K : Compare] MultiIndexTable::add_ordered_index(
  self : MultiIndexTable[Row],
  extract : (Row) -> K,
) -> OrderedIndex[Row, K] {
  let entries : Array[(K, @seq.SlotKey[Row])] = []
  for pk in self.rows.keys() {
    match self.rows.get(pk) {
      Some(row) => ordered_insert_entry(entries, extract(row), pk)
      None => ()
    }
  }
  self.hooks.push({
    check_insert: fn(_, _) { true },
    apply_insert: fn(pk, row) {
      ordered_insert_entry(entries, extract(row), pk)
    },
    apply_remove: fn(pk, row) {
      let k = extract(row)
      let mut i = ordered_pos(entries, k)
      while i < entries.length() && entries[i].0.compare(k) == 0 {
        if slot_eq(entries[i].1, pk) {
          ignore(entries.remove(i))
          break
        }
        i = i + 1
      }
    },
    apply_clear: fn() { entries.clear() },
  })
  { table: self, entries, }
}
