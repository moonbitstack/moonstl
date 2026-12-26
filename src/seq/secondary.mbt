///|
/// A side table keyed by the slots of another map: it holds a value per slot and
/// never invents a slot of its own. `resize` tells it how many slots the owner
/// has; a key outside that range is refused, which is how a side table stays in
/// step with the store it describes instead of quietly growing past it.
pub struct SecondaryMap[T] {
  values : Array[T?]
  mut slots : Int32
}

///|
/// An empty side table, with no slots until `resize` says how many the owning map has.
pub fn[T] SecondaryMap::new() -> SecondaryMap[T] {
  { values: [], slots: 0, }
}

///|
/// Tells the side table how many slots the owning map has.
pub fn[T] SecondaryMap::resize(
  self : SecondaryMap[T],
  slots~ : Int32,
) -> Unit raise @spec.Refused {
  if slots < 0 {
    raise @spec.Refused::Capacity(got=slots)
  }
  while self.values.length() < slots {
    self.values.push(None)
  }
  self.slots = slots
}

///|
/// The value at the slot `key` names, or `None` when that slot holds nothing.
pub fn[T] SecondaryMap::get(self : SecondaryMap[T], key : SlotKey[T]) -> T? {
  if key.index < 0 || key.index >= self.slots {
    return None
  }
  self.values[key.index]
}

///|
/// The value at the slot `key` names; aborts when the slot holds nothing.
#callsite(autofill(loc))
pub fn[T] SecondaryMap::at(
  self : SecondaryMap[T],
  key : SlotKey[T],
  loc~ : SourceLoc,
) -> T {
  match self.get(key) {
    Some(value) => value
    None => abort("\{loc}: moonstl: a secondary map slot that holds nothing")
  }
}

///|
/// Indexing operator alias for `SecondaryMap::at`.
#alias("_[_]")
pub fn[T] SecondaryMap::index(self : SecondaryMap[T], key : SlotKey[T]) -> T {
  self.at(key)
}

///|
/// Stores `value` at the slot `key` names, refusing a slot past the size `resize` was given.
pub fn[T] SecondaryMap::set(
  self : SecondaryMap[T],
  key : SlotKey[T],
  value : T,
) -> Unit raise @spec.Refused {
  if key.index < 0 || key.index >= self.slots {
    raise @spec.Refused::Capacity(got=key.index)
  }
  self.values[key.index] = Some(value)
}

///|
/// Stores `value` at the slot `key` names; aborts if `key.index` is out of bounds.
#callsite(autofill(loc))
pub fn[T] SecondaryMap::set_at(
  self : SecondaryMap[T],
  key : SlotKey[T],
  value : T,
  loc~ : SourceLoc,
) -> Unit {
  if key.index < 0 || key.index >= self.slots {
    abort("\{loc}: moonstl: a secondary map slot out of bounds")
  }
  self.values[key.index] = Some(value)
}

///|
/// Indexed assignment operator alias for `SecondaryMap::set_at`.
#alias("_[_]=_")
pub fn[T] SecondaryMap::set_index(
  self : SecondaryMap[T],
  key : SlotKey[T],
  value : T,
) -> Unit {
  self.set_at(key, value)
}

///|
/// Empties the slot `key` names and hands back the value.
pub fn[T] SecondaryMap::remove(self : SecondaryMap[T], key : SlotKey[T]) -> T? {
  match self.get(key) {
    Some(value) => {
      self.values[key.index] = None
      Some(value)
    }
    None => None
  }
}

///|
/// Whether the slot `key` names holds a value.
pub fn[T] SecondaryMap::contains(
  self : SecondaryMap[T],
  key : SlotKey[T],
) -> Bool {
  self.get(key) is Some(_)
}

///|
/// How many slots hold a value.
pub fn[T] SecondaryMap::length(self : SecondaryMap[T]) -> Int32 {
  let mut count = 0
  for value in self.values {
    if value is Some(_) {
      count = count + 1
    }
  }
  count
}

///|
/// Whether no slot holds a value.
pub fn[T] SecondaryMap::is_empty(self : SecondaryMap[T]) -> Bool {
  self.length() == 0
}

///|
/// The values that are held, in slot order.
pub fn[T] SecondaryMap::iter(self : SecondaryMap[T]) -> Iter[T] {
  let mut cursor = 0
  Iter::Iter(() => {
    while cursor < self.slots {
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
/// Empties every slot, keeping the size `resize` set.
pub fn[T] SecondaryMap::clear(self : SecondaryMap[T]) -> Unit {
  for i in 0..<self.values.length() {
    self.values[i] = None
  }
}

///|
/// A copy that owns its array: a change to either table is invisible to the other.
pub fn[T] SecondaryMap::copy(self : SecondaryMap[T]) -> SecondaryMap[T] {
  { values: self.values.copy(), slots: self.slots, }
}
