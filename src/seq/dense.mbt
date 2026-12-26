///|
/// A slot map that also keeps the entries in a dense array, so iteration follows
/// insertion order and a removal moves the last entry into the hole. The keys are
/// the same `SlotKey`s a `SlotMap` hands out; what changes is that the entries
/// are contiguous while they live, which is what a caller who walks the whole
/// container wants.
pub struct DenseSlotMap[T] {
  values : Array[T?]
  generations : Array[UInt32]
  /// The slot of each dense position.
  dense : Array[Int32]
  /// The dense position of each slot, `-1` when the slot is empty.
  positions : Array[Int32]
  free : Array[Int32]
  mut len : Int32
}

///|
/// An empty map with room for `capacity` values, keeping the values dense as well as the slots.
pub fn[T] DenseSlotMap::new(capacity~ : Int32 = 0) -> DenseSlotMap[T] {
  let values : Array[T?] = []
  let generations : Array[UInt32] = []
  let positions : Array[Int32] = []
  if capacity > 0 {
    values.reserve_capacity(capacity)
    generations.reserve_capacity(capacity)
    positions.reserve_capacity(capacity)
  }
  { values, generations, dense: [], positions, free: [], len: 0, }
}

///|
/// Stores `value` and returns the key that names it; the value joins the dense run in insertion order.
pub fn[T] DenseSlotMap::insert(self : DenseSlotMap[T], value : T) -> SlotKey[T] {
  let slot = match self.free.pop() {
    Some(slot) => {
      self.values[slot] = Some(value)
      slot
    }
    None => {
      self.values.push(Some(value))
      self.generations.push(0U)
      self.positions.push(-1)
      self.values.length() - 1
    }
  }
  self.positions[slot] = self.dense.length()
  self.dense.push(slot)
  self.len = self.len + 1
  { index: slot, generation: self.generations[slot], }
}

///|
/// The value `key` names, or `None` when the slot is empty or has been reused since the key was issued.
pub fn[T] DenseSlotMap::get(self : DenseSlotMap[T], key : SlotKey[T]) -> T? {
  if key.index < 0 || key.index >= self.values.length() {
    return None
  }
  if self.generations[key.index] != key.generation {
    return None
  }
  self.values[key.index]
}

///|
/// The value `key` names; aborts when the key is stale or the slot is empty.
#callsite(autofill(loc))
pub fn[T] DenseSlotMap::at(
  self : DenseSlotMap[T],
  key : SlotKey[T],
  loc~ : SourceLoc,
) -> T {
  match self.get(key) {
    Some(value) => value
    None => abort("\{loc}: moonstl: a slot key that holds nothing")
  }
}

///|
/// Indexing operator alias for `DenseSlotMap::at`.
#alias("_[_]")
pub fn[T] DenseSlotMap::index(self : DenseSlotMap[T], key : SlotKey[T]) -> T {
  self.at(key)
}

///|
/// Replaces the value `key` names and reports whether the key still named one.
pub fn[T] DenseSlotMap::set(
  self : DenseSlotMap[T],
  key : SlotKey[T],
  value : T,
) -> Bool {
  match self.get(key) {
    Some(_) => {
      self.values[key.index] = Some(value)
      true
    }
    None => false
  }
}

///|
/// Replaces the value `key` names; aborts when the key is stale or the slot is empty.
#callsite(autofill(loc))
pub fn[T] DenseSlotMap::set_at(
  self : DenseSlotMap[T],
  key : SlotKey[T],
  value : T,
  loc~ : SourceLoc,
) -> Unit {
  if !self.set(key, value) {
    abort("\{loc}: moonstl: a slot key that holds nothing")
  }
}

///|
/// Indexed assignment operator alias for `DenseSlotMap::set_at`.
#alias("_[_]=_")
pub fn[T] DenseSlotMap::set_index(
  self : DenseSlotMap[T],
  key : SlotKey[T],
  value : T,
) -> Unit {
  self.set_at(key, value)
}

///|
/// Empties the slot and hands back the value; the last value moves into its place in the dense run, so iteration order changes.
pub fn[T] DenseSlotMap::remove(self : DenseSlotMap[T], key : SlotKey[T]) -> T? {
  match self.get(key) {
    Some(value) => {
      let slot = key.index
      let position = self.positions[slot]
      let last = self.dense.length() - 1
      if position != last {
        let moved = self.dense[last]
        self.dense[position] = moved
        self.positions[moved] = position
      }
      let _ = self.dense.pop()
      self.positions[slot] = -1
      self.values[slot] = None
      self.generations[slot] = self.generations[slot] + 1U
      self.free.push(slot)
      self.len = self.len - 1
      Some(value)
    }
    None => None
  }
}

///|
/// Whether `key` still names a value.
pub fn[T] DenseSlotMap::contains(
  self : DenseSlotMap[T],
  key : SlotKey[T],
) -> Bool {
  self.get(key) is Some(_)
}

///|
/// How many values the map holds.
pub fn[T] DenseSlotMap::length(self : DenseSlotMap[T]) -> Int32 {
  self.len
}

///|
/// How many slots the map has room for before it grows.
pub fn[T] DenseSlotMap::capacity(self : DenseSlotMap[T]) -> Int32 {
  self.values.length()
}

///|
/// Whether the map holds no value.
pub fn[T] DenseSlotMap::is_empty(self : DenseSlotMap[T]) -> Bool {
  self.len == 0
}

///|
/// The entries in insertion order.
pub fn[T] DenseSlotMap::iter(self : DenseSlotMap[T]) -> Iter[T] {
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= self.dense.length() {
      None
    } else {
      let slot = self.dense[cursor]
      cursor = cursor + 1
      self.values[slot]
    }
  })
}

///|
/// The keys of the occupied slots, in insertion order.
pub fn[T] DenseSlotMap::keys(self : DenseSlotMap[T]) -> Iter[SlotKey[T]] {
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= self.dense.length() {
      None
    } else {
      let slot = self.dense[cursor]
      cursor = cursor + 1
      let key : SlotKey[T] = {
        index: slot,
        generation: self.generations[slot],
      }
      Some(key)
    }
  })
}

///|
/// Every occupied key and its value, in insertion order.
pub fn[T] DenseSlotMap::iter2(self : DenseSlotMap[T]) -> Iter2[SlotKey[T], T] {
  let mut cursor = 0
  Iter2(
    Iter::Iter(() => {
      if cursor >= self.dense.length() {
        None
      } else {
        let slot = self.dense[cursor]
        cursor = cursor + 1
        let key : SlotKey[T] = {
          index: slot,
          generation: self.generations[slot],
        }
        match self.values[slot] {
          Some(value) => Some((key, value))
          None => None
        }
      }
    }),
  )
}

///|
/// The values in insertion order, as a new array.
pub fn[T] DenseSlotMap::to_array(self : DenseSlotMap[T]) -> Array[T] {
  let out : Array[T] = []
  for value in self.iter() {
    out.push(value)
  }
  out
}

///|
/// Removes every value and returns every slot to the free list.
pub fn[T] DenseSlotMap::clear(self : DenseSlotMap[T]) -> Unit {
  self.values.clear()
  self.generations.clear()
  self.dense.clear()
  self.positions.clear()
  self.free.clear()
  self.len = 0
}

///|
/// A copy that owns its arrays: a change to either map is invisible to the other.
pub fn[T] DenseSlotMap::copy(self : DenseSlotMap[T]) -> DenseSlotMap[T] {
  {
    values: self.values.copy(),
    generations: self.generations.copy(),
    dense: self.dense.copy(),
    positions: self.positions.copy(),
    free: self.free.copy(),
    len: self.len,
  }
}
