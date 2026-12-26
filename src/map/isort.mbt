///|
/// Removes `key` the way `swap_remove` does and hands back the value it held.
pub fn[K : Hash + Eq, V] IndexMap::remove(self : IndexMap[K, V], key : K) -> V? {
  match self.find(key) {
    Some(index) => {
      let (_, value) = self.swap_remove_index(index).unwrap()
      Some(value)
    }
    None => None
  }
}

///|
/// Removes `key` by moving the last entry into its position, so the entries stay dense and the cost is O(1). The positions of the entries after the hole therefore change.
pub fn[K : Hash + Eq, V] IndexMap::swap_remove(
  self : IndexMap[K, V],
  key : K,
) -> V? {
  self.remove(key)
}

///|
/// Removes `key` by shifting every later entry down one position, so the positions that remain are the ones they were; O(n).
pub fn[K : Hash + Eq, V] IndexMap::shift_remove(
  self : IndexMap[K, V],
  key : K,
) -> V? {
  match self.find(key) {
    Some(index) => {
      let (_, value) = self.shift_remove_index(index).unwrap()
      Some(value)
    }
    None => None
  }
}

///|
/// Moves the entry at `from` to `to`, shifting everything between them.
pub fn[K, V] IndexMap::move_index(
  self : IndexMap[K, V],
  from : Int32,
  to : Int32,
) -> Unit {
  let size = self.entries.length()
  if from < 0 || from >= size || to < 0 || to >= size || from == to {
    return
  }
  let entry = self.entries[from]
  let hash = self.hashes[from]
  if from < to {
    for i in from..<to {
      self.entries[i] = self.entries[i + 1]
      self.hashes[i] = self.hashes[i + 1]
      self.slot_of[i] = self.slot_of[i + 1]
      self.slots[self.slot_of[i]] = i
    }
  } else {
    let mut i = from
    while i > to {
      self.entries[i] = self.entries[i - 1]
      self.hashes[i] = self.hashes[i - 1]
      self.slot_of[i] = self.slot_of[i - 1]
      self.slots[self.slot_of[i]] = i
      i = i - 1
    }
  }
  self.entries[to] = entry
  self.hashes[to] = hash
  self.rebuild()
}

///|
/// Exchanges the entries at two positions. Both keys keep their slots in the table, so this costs a swap and not a rehash; an index that is out of range leaves the map as it was.
pub fn[K, V] IndexMap::swap_indices(
  self : IndexMap[K, V],
  a : Int32,
  b : Int32,
) -> Unit {
  let size = self.entries.length()
  if a < 0 || a >= size || b < 0 || b >= size || a == b {
    return
  }
  let entry = self.entries[a]
  let hash = self.hashes[a]
  self.entries[a] = self.entries[b]
  self.hashes[a] = self.hashes[b]
  self.entries[b] = entry
  self.hashes[b] = hash
  let slot_a = self.slot_of[a]
  let slot_b = self.slot_of[b]
  self.slot_of[a] = slot_b
  self.slot_of[b] = slot_a
  self.slots[self.slot_of[a]] = a
  self.slots[self.slot_of[b]] = b
}

///|
fn[K, V] IndexMap::resort(
  self : IndexMap[K, V],
  cmp : ((K, V), (K, V)) -> Int32,
) -> Unit {
  let items : Array[((K, V), Int32)] = []
  for i in 0..<self.entries.length() {
    items.push((self.entries[i], self.hashes[i]))
  }
  items.sort_by((a, b) => cmp(a.0, b.0))
  for i in 0..<items.length() {
    self.entries[i] = items[i].0
    self.hashes[i] = items[i].1
  }
  self.rebuild()
}

///|
/// Sorts the entries by key and renumbers the positions.
pub fn[K : Compare, V] IndexMap::sort_keys(self : IndexMap[K, V]) -> Unit {
  self.resort((a, b) => a.0.compare(b.0))
}

///|
/// Reorders the entries by `cmp`, which sees the whole entry rather than only its key, and renumbers the positions.
pub fn[K, V] IndexMap::sort_by(
  self : IndexMap[K, V],
  cmp : ((K, V), (K, V)) -> Int32,
) -> Unit {
  self.resort(cmp)
}

///|
/// Reorders the entries by a projection of the key and renumbers the positions.
pub fn[K, V, R : Compare] IndexMap::sort_by_key(
  self : IndexMap[K, V],
  project~ : (K) -> R,
) -> Unit {
  self.resort((a, b) => project(a.0).compare(project(b.0)))
}

///|
/// The entries from `start` for `len` positions, clamped to the container.
pub fn[K, V] IndexMap::range(
  self : IndexMap[K, V],
  start~ : Int32,
  len~ : Int32,
) -> Iter[(K, V)] {
  let from = if start < 0 { 0 } else { start }
  let size = self.entries.length()
  let stop = if from >= size {
    from
  } else if len < 0 {
    from
  } else if from + len > size {
    size
  } else {
    from + len
  }
  let mut cursor = from
  Iter::Iter(() => {
    if cursor >= stop {
      None
    } else {
      let entry = self.entries[cursor]
      cursor = cursor + 1
      Some(entry)
    }
  })
}

///|
/// The entries in position order.
pub fn[K, V] IndexMap::iter(self : IndexMap[K, V]) -> Iter[(K, V)] {
  self.range(start=0, len=self.entries.length())
}

///|
/// The keys and the values in position order, as a two-part iterator.
pub fn[K, V] IndexMap::iter2(self : IndexMap[K, V]) -> Iter2[K, V] {
  let walk = self.iter()
  Iter2(Iter::Iter(() => walk.next(), size_hint=self.length()))
}

///|
/// The keys in position order.
pub fn[K, V] IndexMap::keys(self : IndexMap[K, V]) -> Iter[K] {
  self.iter().map(entry => entry.0)
}

///|
/// The values in position order.
pub fn[K, V] IndexMap::values(self : IndexMap[K, V]) -> Iter[V] {
  self.iter().map(entry => entry.1)
}

///|
/// How many entries the map holds.
pub fn[K, V] IndexMap::length(self : IndexMap[K, V]) -> Int32 {
  self.entries.length()
}

///|
/// Whether the map holds no entry.
pub fn[K, V] IndexMap::is_empty(self : IndexMap[K, V]) -> Bool {
  self.entries.length() == 0
}

///|
/// The number of slots the table has, which is what `reserve_capacity` raises.
pub fn[K, V] IndexMap::capacity(self : IndexMap[K, V]) -> Int32 {
  self.slots.length()
}

///|
/// Lays the table out again with room for `capacity` entries, so the inserts that follow do not rehash.
pub fn[K, V] IndexMap::reserve_capacity(
  self : IndexMap[K, V],
  capacity~ : Int32,
) -> Unit {
  if capacity > 0 && capacity * 2 > self.slots.length() {
    let wanted = bucket_count(capacity * 2)
    let buckets = if wanted > self.slots.length() {
      wanted
    } else {
      self.slots.length() * 2
    }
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
}

///|
/// Lays the table out again at the smallest size that holds the entries, dropping the slots removals left behind.
pub fn[K, V] IndexMap::shrink_to_fit(self : IndexMap[K, V]) -> Unit {
  self.rebuild()
}

///|
/// Removes every entry, keeping the seed the map was made with.
pub fn[K, V] IndexMap::clear(self : IndexMap[K, V]) -> Unit {
  self.entries.clear()
  self.hashes.clear()
  self.slot_of.clear()
  self.slots = Array::make(8, slot_free)
  self.live = 0
  self.graves = 0
}

///|
/// Keeps the entries the predicate accepts, in their order, and renumbers the
/// positions when any were dropped.
pub fn[K, V] IndexMap::retain(
  self : IndexMap[K, V],
  f : (K, V) -> Bool,
) -> Unit {
  let kept : Array[(K, V)] = []
  let kept_hashes : Array[Int32] = []
  for i in 0..<self.entries.length() {
    if f(self.entries[i].0, self.entries[i].1) {
      kept.push(self.entries[i])
      kept_hashes.push(self.hashes[i])
    }
  }
  if kept.length() != self.entries.length() {
    self.entries = kept
    self.hashes = kept_hashes
    self.rebuild()
  }
}

///|
/// Keeps the first `length` entries and drops the rest; a length past the end leaves the map alone.
pub fn[K, V] IndexMap::truncate(self : IndexMap[K, V], length : Int32) -> Unit {
  let keep = if length < 0 { 0 } else { length }
  if keep >= self.entries.length() {
    return
  }
  while self.entries.length() > keep {
    let _ = self.entries.pop()
    let _ = self.hashes.pop()
    let _ = self.slot_of.pop()
  }
  self.rebuild()
}

///|
/// The entries from `at` on, as a new map; this map keeps the ones before it.
pub fn[K : Hash + Eq, V] IndexMap::split_off(
  self : IndexMap[K, V],
  at : Int32,
) -> IndexMap[K, V] {
  let tail : IndexMap[K, V] = IndexMap::new(hash_seed=self.seed)
  let size = self.entries.length()
  let cut = if at < 0 { 0 } else if at > size { size } else { at }
  for i in cut..<size {
    let _ = tail.set(self.entries[i].0, self.entries[i].1)
  }
  self.truncate(cut)
  tail
}

///|
/// A copy that owns its arrays: a change to either map is invisible to the other.
pub fn[K, V] IndexMap::copy(self : IndexMap[K, V]) -> IndexMap[K, V] {
  {
    entries: self.entries.copy(),
    hashes: self.hashes.copy(),
    slots: self.slots.copy(),
    slot_of: self.slot_of.copy(),
    live: self.live,
    graves: self.graves,
    seed: self.seed,
  }
}

///|
/// The entries in position order, as a new array.
pub fn[K, V] IndexMap::to_array(self : IndexMap[K, V]) -> Array[(K, V)] {
  self.entries.copy()
}
