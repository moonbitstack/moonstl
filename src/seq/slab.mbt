///|
/// An index-addressed store that reuses the indices it frees. An index carries
/// no generation, so a caller that keeps one past a `remove` and a later
/// `insert` reaches the new occupant: that is the trade a `Slab` makes for
/// handing out plain integers, and the reason `SlotMap` exists beside it.
pub struct Slab[T] {
  values : Array[T?]
  free : Array[Int32]
  mut len : Int32
}

///|
/// An empty slab with room for `capacity` values.
pub fn[T] Slab::new(capacity~ : Int32 = 0) -> Slab[T] {
  let values : Array[T?] = []
  if capacity > 0 {
    values.reserve_capacity(capacity)
  }
  { values, free: [], len: 0, }
}

///|
/// Stores `value` in the lowest free index, or at the end, and returns the index.
pub fn[T] Slab::insert(self : Slab[T], value : T) -> Int32 {
  match self.free.pop() {
    Some(index) => {
      self.values[index] = Some(value)
      self.len = self.len + 1
      index
    }
    None => {
      self.values.push(Some(value))
      self.len = self.len + 1
      self.values.length() - 1
    }
  }
}

///|
/// The value at `index`, or `None` when that slot holds nothing.
pub fn[T] Slab::get(self : Slab[T], index : Int32) -> T? {
  match self.values.get(index) {
    Some(value) => value
    None => None
  }
}

///|
/// The value at `index`; aborts when the slot holds nothing, as an array does past its end.
#callsite(autofill(loc))
pub fn[T] Slab::at(self : Slab[T], index : Int32, loc~ : SourceLoc) -> T {
  match self.get(index) {
    Some(value) => value
    None => abort("\{loc}: moonstl: a slab index that holds nothing")
  }
}

///|
/// Indexing operator alias for `Slab::at`.
#alias("_[_]")
pub fn[T] Slab::index(self : Slab[T], index : Int32) -> T {
  self.at(index)
}

///|
/// Replaces the value at `index` and reports whether the slot held one; a free slot is left alone.
pub fn[T] Slab::set(self : Slab[T], index : Int32, value : T) -> Bool {
  match self.get(index) {
    Some(_) => {
      self.values[index] = Some(value)
      true
    }
    None => false
  }
}

///|
/// Replaces the value at `index`; aborts when the slot holds nothing.
#callsite(autofill(loc))
pub fn[T] Slab::set_at(
  self : Slab[T],
  index : Int32,
  value : T,
  loc~ : SourceLoc,
) -> Unit {
  if !self.set(index, value) {
    abort("\{loc}: moonstl: a slab index that holds nothing")
  }
}

///|
/// Indexed assignment operator alias for `Slab::set_at`.
#alias("_[_]=_")
pub fn[T] Slab::set_index(self : Slab[T], index : Int32, value : T) -> Unit {
  self.set_at(index, value)
}

///|
/// Empties the slot and hands back the value; the next `insert` reuses the slot, so a stale index reaches the new occupant.
pub fn[T] Slab::remove(self : Slab[T], index : Int32) -> T? {
  match self.get(index) {
    Some(value) => {
      self.values[index] = None
      self.free.push(index)
      self.len = self.len - 1
      Some(value)
    }
    None => None
  }
}

///|
/// Whether `index` names a slot that holds a value.
pub fn[T] Slab::contains(self : Slab[T], index : Int32) -> Bool {
  self.get(index) is Some(_)
}

///|
/// How many values the slab holds.
pub fn[T] Slab::length(self : Slab[T]) -> Int32 {
  self.len
}

///|
/// The number of indices ever handed out, live or free.
pub fn[T] Slab::capacity(self : Slab[T]) -> Int32 {
  self.values.length()
}

///|
/// Whether the slab holds no value.
pub fn[T] Slab::is_empty(self : Slab[T]) -> Bool {
  self.len == 0
}

///|
/// The values in slot order, skipping the free slots.
pub fn[T] Slab::iter(self : Slab[T]) -> Iter[T] {
  let mut cursor = 0
  Iter::Iter(() => {
    while cursor < self.values.length() {
      match self.values[cursor] {
        Some(value) => {
          cursor = cursor + 1
          return Some(value)
        }
        None => cursor = cursor + 1
      }
    }
    None
  })
}

///|
/// The occupied indices, ascending.
pub fn[T] Slab::keys(self : Slab[T]) -> Iter[Int32] {
  let mut cursor = 0
  Iter::Iter(() => {
    while cursor < self.values.length() {
      if self.values[cursor] is Some(_) {
        let index = cursor
        cursor = cursor + 1
        return Some(index)
      }
      cursor = cursor + 1
    }
    None
  })
}

///|
/// Removes every value and returns every slot to the free list.
pub fn[T] Slab::clear(self : Slab[T]) -> Unit {
  self.values.clear()
  self.free.clear()
  self.len = 0
}

///|
/// A copy that owns its arrays: a change to either slab is invisible to the other.
pub fn[T] Slab::copy(self : Slab[T]) -> Slab[T] {
  { values: self.values.copy(), free: self.free.copy(), len: self.len, }
}
