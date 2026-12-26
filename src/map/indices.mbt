///|
/// Typed handle to a unique hash secondary index synchronized with a
/// `MultiIndexTable`.
struct UniqueIndex[Row, K] {
  table : MultiIndexTable[Row]
  by_key : IndexMap[K, @seq.SlotKey[Row]]
}

///|
/// Typed handle to a non-unique multi-hash secondary index synchronized with a
/// `MultiIndexTable`.
struct HashIndex[Row, K] {
  table : MultiIndexTable[Row]
  by_key : IndexMap[K, Array[@seq.SlotKey[Row]]]
  mut total : Int32
}

///|
/// Typed handle to an ordered range secondary index synchronized with a
/// `MultiIndexTable`.
struct OrderedIndex[Row, K] {
  table : MultiIndexTable[Row]
  entries : Array[(K, @seq.SlotKey[Row])]
}

///|
/// Looks up `(primary_key, row)` by unique key `key`.
pub fn[Row, K : Hash + Eq] UniqueIndex::get(
  self : UniqueIndex[Row, K],
  key : K,
) -> (@seq.SlotKey[Row], Row)? {
  match self.by_key.get(key) {
    Some(pk) =>
      match self.table.get(pk) {
        Some(row) => Some((pk, row))
        None => None
      }
    None => None
  }
}

///|
/// Whether `key` is present in this unique index.
pub fn[Row, K : Hash + Eq] UniqueIndex::contains(
  self : UniqueIndex[Row, K],
  key : K,
) -> Bool {
  self.by_key.contains(key)
}

///|
/// Number of indexed keys in this unique index.
pub fn[Row, K] UniqueIndex::length(self : UniqueIndex[Row, K]) -> Int32 {
  self.by_key.length()
}

///|
/// Returns all `(primary_key, row)` pairs matching `key`.
pub fn[Row, K : Hash + Eq] HashIndex::get(
  self : HashIndex[Row, K],
  key : K,
) -> Array[(@seq.SlotKey[Row], Row)] {
  let out : Array[(@seq.SlotKey[Row], Row)] = []
  match self.by_key.get(key) {
    Some(pks) =>
      for pk in pks {
        match self.table.get(pk) {
          Some(row) => out.push((pk, row))
          None => ()
        }
      }
    None => ()
  }
  out
}

///|
/// Number of indexed entries across all keys.
pub fn[Row, K] HashIndex::length(self : HashIndex[Row, K]) -> Int32 {
  self.total
}

///|
/// Returns all `(primary_key, row)` pairs whose key lies in `[start, end]`.
pub fn[Row, K : Compare] OrderedIndex::range(
  self : OrderedIndex[Row, K],
  start~ : K,
  end~ : K,
) -> Array[(@seq.SlotKey[Row], Row)] {
  let out : Array[(@seq.SlotKey[Row], Row)] = []
  let mut i = ordered_pos(self.entries, start)
  while i < self.entries.length() && self.entries[i].0.compare(end) <= 0 {
    let pk = self.entries[i].1
    match self.table.get(pk) {
      Some(row) => out.push((pk, row))
      None => ()
    }
    i = i + 1
  }
  out
}

///|
/// Number of indexed entries in this ordered index.
pub fn[Row, K] OrderedIndex::length(self : OrderedIndex[Row, K]) -> Int32 {
  self.entries.length()
}
