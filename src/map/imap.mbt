///|
/// An associative container that keeps insertion order and gives every entry a
/// position: `get_index` reads by position, `get_index_of` reads the position of
/// a key, and the entries can be reordered without touching the table's
/// contents. `swap_remove` is the default removal because it is O(1); a caller
/// that needs the remaining positions to stay contiguous uses `shift_remove`.
///
/// ```mbt check
/// test {
///   let map : @map.IndexMap[String, Int32] = @map.IndexMap::new()
///   let _ = map.set("a", 1)
///   let _ = map.set("b", 2)
///   @test.assert_eq(map.get_index_of("b"), Some(1))
///   @test.assert_eq(map.get_index(0), Some(("a", 1)))
///   let _ = map.swap_remove("a")
///   @test.assert_eq(map.get_index(0), Some(("b", 2)))
/// }
/// ```
pub struct IndexMap[K, V] {
  /// The entries, dense and in position order.
  mut entries : Array[(K, V)]
  /// The hash of each entry, kept beside it so a reorder never rehashes.
  mut hashes : Array[Int32]
  /// The open-addressed table: a slot holds an entry index, or one of the two
  /// markers above.
  mut slots : Array[Int32]
  /// Where each entry sits in the table, so a swap or a shift can repoint one
  /// entry without a search.
  mut slot_of : Array[Int32]
  mut live : Int32
  mut graves : Int32
  seed : Int32
}

///|
/// A table with room for `capacity` entries, laid out from `hash_seed`. A fixed
/// seed makes the layout, and with it nothing visible, reproducible; the order
/// of the entries does not depend on it.
pub fn[K, V] IndexMap::new(
  capacity~ : Int32 = 0,
  hash_seed~ : Int32 = @spec.hash_seed(),
) -> IndexMap[K, V] {
  let buckets = bucket_count(if capacity > 0 { capacity * 2 } else { 8 })
  {
    entries: [],
    hashes: [],
    slots: Array::make(buckets, slot_free),
    slot_of: [],
    live: 0,
    graves: 0,
    seed: hash_seed,
  }
}

///|
/// A map holding the entries written out, in the order given. A key that appears twice keeps its first position and takes the last value.
pub fn[K : Hash + Eq, V] IndexMap::from_array(
  entries : ArrayView[(K, V)],
  hash_seed~ : Int32 = @spec.hash_seed(),
) -> IndexMap[K, V] {
  let map : IndexMap[K, V] = IndexMap::new(
    capacity=entries.length(),
    hash_seed~,
  )
  for entry in entries {
    let _ = map.set(entry.0, entry.1)
  }
  map
}

///|
/// A map holding the entries the iterator yields, in the order they arrive.
pub fn[K : Hash + Eq, V] IndexMap::from_iter(
  entries : Iter[(K, V)],
  hash_seed~ : Int32 = @spec.hash_seed(),
) -> IndexMap[K, V] {
  let map : IndexMap[K, V] = IndexMap::new(hash_seed~)
  for entry in entries {
    let _ = map.set(entry.0, entry.1)
  }
  map
}

///|
/// The entry index of `key`, or `None`. Probing continues past a dead slot,
/// because a key inserted into a reused slot sits behind one.
fn[K : Hash + Eq, V] IndexMap::find(self : IndexMap[K, V], key : K) -> Int32? {
  let mask = self.slots.length() - 1
  let hash = hash_seeded(key, self.seed)
  let mut i = hash & mask
  while true {
    let entry = self.slots[i]
    if entry == slot_free {
      return None
    }
    if entry >= 0 && self.hashes[entry] == hash && self.entries[entry].0 == key {
      return Some(entry)
    }
    i = (i + 1) & mask
  }
  None
}

///|
/// Rebuilds the table from the entries. Called after a reorder, and when the
/// dead slots outnumber the live ones.
fn[K, V] IndexMap::rebuild(self : IndexMap[K, V]) -> Unit {
  let buckets = bucket_count(
    if self.entries.length() == 0 {
      8
    } else {
      self.entries.length() * 2
    },
  )
  self.slots = Array::make(buckets, slot_free)
  self.slot_of = Array::make(self.entries.length(), -1)
  self.live = 0
  self.graves = 0
  let mask = buckets - 1
  for index in 0..<self.entries.length() {
    let hash = self.hashes[index]
    let mut slot = hash & mask
    while self.slots[slot] != slot_free {
      slot = (slot + 1) & mask
    }
    self.slots[slot] = index
    self.slot_of[index] = slot
    self.live = self.live + 1
  }
}

///|
/// The entry index of `key` after storing `value` there, and the value that was
/// there before. The position of an existing entry does not change.
pub fn[K : Hash + Eq, V] IndexMap::insert_full(
  self : IndexMap[K, V],
  key : K,
  value : V,
) -> (Int32, V?) {
  match self.find(key) {
    Some(index) => {
      let old = self.entries[index].1
      let held = self.entries[index].0
      self.entries[index] = (held, value)
      (index, Some(old))
    }
    None => {
      if (self.live + self.graves + 1) * 4 >= self.slots.length() * 3 {
        self.rebuild()
      }
      let hash = hash_seeded(key, self.seed)
      let mask = self.slots.length() - 1
      let mut slot = hash & mask
      let mut dead = -1
      while true {
        let entry = self.slots[slot]
        if entry == slot_free {
          break
        }
        if entry == slot_dead && dead < 0 {
          dead = slot
        }
        slot = (slot + 1) & mask
      }
      let chosen = if dead >= 0 { dead } else { slot }
      let index = self.entries.length()
      self.entries.push((key, value))
      self.hashes.push(hash)
      self.slot_of.push(chosen)
      self.slots[chosen] = index
      if dead >= 0 {
        self.graves = self.graves - 1
      }
      self.live = self.live + 1
      (index, None)
    }
  }
}

///|
/// Stores `value` under `key` and returns the value it replaced.
pub fn[K : Hash + Eq, V] IndexMap::set(
  self : IndexMap[K, V],
  key : K,
  value : V,
) -> V? {
  let (_, old) = self.insert_full(key, value)
  old
}

///|
/// Replaces the value of an entry that is already there, and reports whether
/// there was one.
pub fn[K : Hash + Eq, V] IndexMap::update(
  self : IndexMap[K, V],
  key : K,
  f : (V) -> V,
) -> Bool {
  match self.find(key) {
    Some(index) => {
      let held = self.entries[index].0
      self.entries[index] = (held, f(self.entries[index].1))
      true
    }
    None => false
  }
}

///|
/// Stores `value` under `key` only when the key is new, which is how a caller
/// keeps the first value written.
pub fn[K : Hash + Eq, V] IndexMap::set_default(
  self : IndexMap[K, V],
  key : K,
  value : V,
) -> V {
  match self.find(key) {
    Some(index) => self.entries[index].1
    None => {
      let _ = self.insert_full(key, value)
      value
    }
  }
}

///|
/// The value under `key`, or `None` when no entry has it.
pub fn[K : Hash + Eq, V] IndexMap::get(self : IndexMap[K, V], key : K) -> V? {
  match self.find(key) {
    Some(index) => Some(self.entries[index].1)
    None => None
  }
}

///|
/// The value under `key`; aborts when `key` is absent.
#alias("_[_]")
pub fn[K : Hash + Eq, V] IndexMap::at(self : IndexMap[K, V], key : K) -> V {
  match self.get(key) {
    Some(v) => v
    None => abort("moonstl: IndexMap key not found")
  }
}

///|
/// Stores `value` under `key`.
#alias("_[_]=_")
pub fn[K : Hash + Eq, V] IndexMap::set_at(
  self : IndexMap[K, V],
  key : K,
  value : V,
) -> Unit {
  ignore(self.set(key, value))
}

///|
/// The key and the value of an entry, which unlike `get` hands back the key the
/// map actually holds.
pub fn[K : Hash + Eq, V] IndexMap::get_key_value(
  self : IndexMap[K, V],
  key : K,
) -> (K, V)? {
  match self.find(key) {
    Some(index) => Some(self.entries[index])
    None => None
  }
}

///|
/// Whether `key` has an entry.
pub fn[K : Hash + Eq, V] IndexMap::contains(
  self : IndexMap[K, V],
  key : K,
) -> Bool {
  self.find(key) is Some(_)
}

///|
/// The entry at position `index`, or `None` when the position is past the last one.
pub fn[K, V] IndexMap::get_index(
  self : IndexMap[K, V],
  index : Int32,
) -> (K, V)? {
  self.entries.get(index)
}

///|
/// The position `key` sits at, or `None` when it has no entry.
pub fn[K : Hash + Eq, V] IndexMap::get_index_of(
  self : IndexMap[K, V],
  key : K,
) -> Int32? {
  self.find(key)
}

///|
/// The position, key and value of `key`, read in one lookup.
pub fn[K : Hash + Eq, V] IndexMap::get_full(
  self : IndexMap[K, V],
  key : K,
) -> (Int32, K, V)? {
  match self.find(key) {
    Some(index) => {
      let (held, value) = self.entries[index]
      Some((index, held, value))
    }
    None => None
  }
}

///|
/// Removes the entry at `index` by moving the last entry into its place, and
/// returns it. The entry that moved keeps its key and takes the removed
/// position.
pub fn[K, V] IndexMap::swap_remove_index(
  self : IndexMap[K, V],
  index : Int32,
) -> (K, V)? {
  let size = self.entries.length()
  if index < 0 || index >= size {
    return None
  }
  let removed = self.entries[index]
  let dead = self.slot_of[index]
  let last = size - 1
  if index != last {
    self.entries[index] = self.entries[last]
    self.hashes[index] = self.hashes[last]
    self.slot_of[index] = self.slot_of[last]
    self.slots[self.slot_of[index]] = index
  }
  let _ = self.entries.pop()
  let _ = self.hashes.pop()
  let _ = self.slot_of.pop()
  self.slots[dead] = slot_dead
  self.live = self.live - 1
  self.graves = self.graves + 1
  Some(removed)
}

///|
/// Removes the entry at `index` and closes the gap, so every entry after it
/// moves down one position.
pub fn[K, V] IndexMap::shift_remove_index(
  self : IndexMap[K, V],
  index : Int32,
) -> (K, V)? {
  let size = self.entries.length()
  if index < 0 || index >= size {
    return None
  }
  let removed = self.entries[index]
  let dead = self.slot_of[index]
  for i in index..<(size - 1) {
    self.entries[i] = self.entries[i + 1]
    self.hashes[i] = self.hashes[i + 1]
    self.slot_of[i] = self.slot_of[i + 1]
    self.slots[self.slot_of[i]] = i
  }
  let _ = self.entries.pop()
  let _ = self.hashes.pop()
  let _ = self.slot_of.pop()
  self.slots[dead] = slot_dead
  self.live = self.live - 1
  self.graves = self.graves + 1
  Some(removed)
}
