///|
/// View into an occupied slot of an `IndexMap`, enabling single-hash in-place
/// reads, updates, and removals without probing the table a second time.
struct OccupiedEntry[K, V] {
  map : IndexMap[K, V]
  index : Int32
}

///|
/// View into a vacant slot of an `IndexMap`, holding the precomputed hash and
/// probe slot so inserting a new value avoids rehashing or re-probing.
struct VacantEntry[K, V] {
  map : IndexMap[K, V]
  key : K
  hash : Int32
  slot : Int32
  reused_grave : Bool
}

///|
/// Single-lookup entry handle into an `IndexMap`, mirroring Rust's
/// `indexmap::map::Entry`.
pub(all) enum Entry[K, V] {
  Occupied(OccupiedEntry[K, V])
  Vacant(VacantEntry[K, V])
}

///|
/// Gets a single-hash entry view for `key` for in-place insert, update, or
/// removal without double hashing.
pub fn[K : Hash + Eq, V] IndexMap::entry(
  self : IndexMap[K, V],
  key : K,
) -> Entry[K, V] {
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
    if entry == slot_dead {
      if dead < 0 {
        dead = slot
      }
    } else if self.hashes[entry] == hash && self.entries[entry].0 == key {
      return Occupied({ map: self, index: entry, })
    }
    slot = (slot + 1) & mask
  }
  if dead >= 0 {
    Vacant({ map: self, key, hash, slot: dead, reused_grave: true, })
  } else {
    Vacant({ map: self, key, hash, slot, reused_grave: false, })
  }
}

///|
/// Returns the key stored in this occupied entry.
pub fn[K, V] OccupiedEntry::key(self : OccupiedEntry[K, V]) -> K {
  self.map.entries[self.index].0
}

///|
/// Returns the current value of this occupied entry.
pub fn[K, V] OccupiedEntry::get(self : OccupiedEntry[K, V]) -> V {
  self.map.entries[self.index].1
}

///|
/// Returns the dense position index of this occupied entry.
pub fn[K, V] OccupiedEntry::index(self : OccupiedEntry[K, V]) -> Int32 {
  self.index
}

///|
/// Replaces the value in place and returns the previous value.
pub fn[K, V] OccupiedEntry::insert(self : OccupiedEntry[K, V], value : V) -> V {
  let (held, old) = self.map.entries[self.index]
  self.map.entries[self.index] = (held, value)
  old
}

///|
/// Transforms the stored value in place using `f` and returns the new value.
pub fn[K, V] OccupiedEntry::modify(
  self : OccupiedEntry[K, V],
  f : (V) -> V,
) -> V {
  let (held, old) = self.map.entries[self.index]
  let next = f(old)
  self.map.entries[self.index] = (held, next)
  next
}

///|
/// Removes this entry in O(1) by swapping the last entry into its hole.
pub fn[K, V] OccupiedEntry::swap_remove(self : OccupiedEntry[K, V]) -> V {
  let (_, value) = self.map.swap_remove_index(self.index).unwrap()
  value
}

///|
/// Removes this entry in O(n) while preserving the order of remaining entries.
pub fn[K, V] OccupiedEntry::shift_remove(self : OccupiedEntry[K, V]) -> V {
  let (_, value) = self.map.shift_remove_index(self.index).unwrap()
  value
}

///|
/// Returns the key that would be inserted.
pub fn[K, V] VacantEntry::key(self : VacantEntry[K, V]) -> K {
  self.key
}

///|
/// Returns the dense index the new entry will occupy when inserted.
pub fn[K, V] VacantEntry::index(self : VacantEntry[K, V]) -> Int32 {
  self.map.entries.length()
}

///|
/// Inserts `value` directly into the pre-probed slot without rehashing.
pub fn[K, V] VacantEntry::insert(self : VacantEntry[K, V], value : V) -> V {
  let index = self.map.entries.length()
  self.map.entries.push((self.key, value))
  self.map.hashes.push(self.hash)
  self.map.slot_of.push(self.slot)
  self.map.slots[self.slot] = index
  if self.reused_grave {
    self.map.graves = self.map.graves - 1
  }
  self.map.live = self.map.live + 1
  value
}

///|
/// Returns the entry's key.
pub fn[K, V] Entry::key(self : Entry[K, V]) -> K {
  match self {
    Occupied(e) => e.key()
    Vacant(e) => e.key()
  }
}

///|
/// Returns the entry's current or prospective dense index.
pub fn[K, V] Entry::index(self : Entry[K, V]) -> Int32 {
  match self {
    Occupied(e) => e.index()
    Vacant(e) => e.index()
  }
}

///|
/// Ensures a value is present by inserting `default` if vacant, returning the
/// final stored value.
pub fn[K, V] Entry::or_insert(self : Entry[K, V], default : V) -> V {
  match self {
    Occupied(e) => e.get()
    Vacant(e) => e.insert(default)
  }
}

///|
/// Ensures a value is present by lazily computing `make()` if vacant.
pub fn[K, V] Entry::or_insert_with(self : Entry[K, V], make : () -> V) -> V {
  match self {
    Occupied(e) => e.get()
    Vacant(e) => e.insert(make())
  }
}

///|
/// Transforms an occupied entry in place before chaining with `or_insert`.
pub fn[K, V] Entry::and_modify(self : Entry[K, V], f : (V) -> V) -> Entry[K, V] {
  match self {
    Occupied(e) => {
      ignore(e.modify(f))
      Occupied(e)
    }
    Vacant(e) => Vacant(e)
  }
}
