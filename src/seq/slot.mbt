///|
/// A handle to a slot of a `SlotMap` or a `DenseSlotMap`. The index says which
/// slot, the generation says which occupant of that slot: a slot that is freed
/// and reused raises its generation, so a key handed out earlier can never reach
/// the new occupant. The type parameter exists only to stop a key of one map
/// from being passed to another; it carries no value.
#warnings("-unused_type_variable")
#derive(Eq, Hash, Debug)
pub(all) struct SlotKey[T] {
  index : Int32
  generation : UInt32
}

///|
pub extend SlotKey with Eq::{equal, not_equal}

///|
pub extend SlotKey with Hash::{hash, hash_combine}

///|
pub extend SlotKey with Debug::{to_repr}

///|
pub impl[T] Show for SlotKey[T] with fn output(self, logger) {
  logger.write_string(
    "SlotKey(\{self.index}, \{self.generation.to_int64().to_string()})",
  )
}

///|
pub extend SlotKey with Show::{to_string, output}

///|
pub impl[T] ToJson for SlotKey[T] with fn to_json(self) {
  Json::array([
    Json::number(self.index.to_double()),
    Json::number(self.generation.to_double()),
  ])
}

///|
pub extend SlotKey with ToJson::{to_json}

///|
pub impl[T] FromJson for SlotKey[T] with fn from_json(json, path) {
  guard json is Json::Array(items) && items.length() == 2 else {
    raise JsonDecodeError((path, "SlotKey: expected a pair"))
  }
  let index : Int32 = FromJson::from_json(items[0], path)
  let generation : Int64 = FromJson::from_json(items[1], path)
  { index, generation: generation.reinterpret_as_uint64().to_uint(), }
}

///|
pub extend SlotKey with FromJson::{from_json}

///|
/// A store whose handles stay valid only while their slot keeps its occupant:
/// every slot carries a generation, a key carries the generation it was handed
/// out under, and a freed slot raises its generation when it is reused. A stale
/// key therefore reads as absent instead of reaching a stranger.
pub struct SlotMap[T] {
  values : Array[T?]
  generations : Array[UInt32]
  free : Array[Int32]
  mut len : Int32
}

///|
/// An empty map with room for `capacity` values.
pub fn[T] SlotMap::new(capacity~ : Int32 = 0) -> SlotMap[T] {
  let values : Array[T?] = []
  let generations : Array[UInt32] = []
  if capacity > 0 {
    values.reserve_capacity(capacity)
    generations.reserve_capacity(capacity)
  }
  { values, generations, free: [], len: 0, }
}

///|
/// Stores `value` in a free slot and returns the key that names it, carrying the slot's generation.
pub fn[T] SlotMap::insert(self : SlotMap[T], value : T) -> SlotKey[T] {
  match self.free.pop() {
    Some(index) => {
      self.values[index] = Some(value)
      self.len = self.len + 1
      { index, generation: self.generations[index], }
    }
    None => {
      self.values.push(Some(value))
      self.generations.push(0U)
      self.len = self.len + 1
      { index: self.values.length() - 1, generation: 0U, }
    }
  }
}

///|
/// The value `key` names, or `None` when the slot is empty or has been reused since the key was issued.
pub fn[T] SlotMap::get(self : SlotMap[T], key : SlotKey[T]) -> T? {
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
pub fn[T] SlotMap::at(
  self : SlotMap[T],
  key : SlotKey[T],
  loc~ : SourceLoc,
) -> T {
  match self.get(key) {
    Some(value) => value
    None => abort("\{loc}: moonstl: a slot key that holds nothing")
  }
}

///|
/// Indexing operator alias for `SlotMap::at`.
#alias("_[_]")
pub fn[T] SlotMap::index(self : SlotMap[T], key : SlotKey[T]) -> T {
  self.at(key)
}

///|
/// Replaces the value `key` names and reports whether the key still named one.
pub fn[T] SlotMap::set(self : SlotMap[T], key : SlotKey[T], value : T) -> Bool {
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
pub fn[T] SlotMap::set_at(
  self : SlotMap[T],
  key : SlotKey[T],
  value : T,
  loc~ : SourceLoc,
) -> Unit {
  if !self.set(key, value) {
    abort("\{loc}: moonstl: a slot key that holds nothing")
  }
}

///|
/// Indexed assignment operator alias for `SlotMap::set_at`.
#alias("_[_]=_")
pub fn[T] SlotMap::set_index(
  self : SlotMap[T],
  key : SlotKey[T],
  value : T,
) -> Unit {
  self.set_at(key, value)
}

///|
/// Empties the slot and hands back the value; the generation moves on, so `key` cannot reach whatever is inserted there next.
pub fn[T] SlotMap::remove(self : SlotMap[T], key : SlotKey[T]) -> T? {
  match self.get(key) {
    Some(value) => {
      self.values[key.index] = None
      self.generations[key.index] = self.generations[key.index] + 1U
      self.free.push(key.index)
      self.len = self.len - 1
      Some(value)
    }
    None => None
  }
}

///|
/// Whether `key` still names a value.
pub fn[T] SlotMap::contains(self : SlotMap[T], key : SlotKey[T]) -> Bool {
  self.get(key) is Some(_)
}

///|
/// How many values the map holds.
pub fn[T] SlotMap::length(self : SlotMap[T]) -> Int32 {
  self.len
}

///|
/// How many slots the map has room for before it grows.
pub fn[T] SlotMap::capacity(self : SlotMap[T]) -> Int32 {
  self.values.length()
}

///|
/// Whether the map holds no value.
pub fn[T] SlotMap::is_empty(self : SlotMap[T]) -> Bool {
  self.len == 0
}

///|
/// The keys of the occupied slots, ascending by slot.
pub fn[T] SlotMap::keys(self : SlotMap[T]) -> Iter[SlotKey[T]] {
  let mut cursor = 0
  Iter::Iter(() => {
    while cursor < self.values.length() {
      if self.values[cursor] is Some(_) {
        let key : SlotKey[T] = {
          index: cursor,
          generation: self.generations[cursor],
        }
        cursor = cursor + 1
        return Some(key)
      }
      cursor = cursor + 1
    }
    None
  })
}

///|
/// The values in slot order, skipping the empty slots.
pub fn[T] SlotMap::iter(self : SlotMap[T]) -> Iter[T] {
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
/// Every occupied key and its value, in slot order.
pub fn[T] SlotMap::iter2(self : SlotMap[T]) -> Iter2[SlotKey[T], T] {
  let keys = self.keys()
  Iter2(keys.map(key => (key, self.at(key))))
}

///|
/// Keeps the entries `f` accepts and removes the rest.
pub fn[T] SlotMap::retain(
  self : SlotMap[T],
  f : (SlotKey[T], T) -> Bool,
) -> Unit {
  for key in self.keys() {
    let value = self.at(key)
    if !f(key, value) {
      let _ = self.remove(key)
    }
  }
}

///|
/// Removes every value and returns every slot to the free list, generations included.
pub fn[T] SlotMap::clear(self : SlotMap[T]) -> Unit {
  self.values.clear()
  self.generations.clear()
  self.free.clear()
  self.len = 0
}

///|
/// A copy that owns its arrays: keys issued by either map keep naming the same values in it.
pub fn[T] SlotMap::copy(self : SlotMap[T]) -> SlotMap[T] {
  {
    values: self.values.copy(),
    generations: self.generations.copy(),
    free: self.free.copy(),
    len: self.len,
  }
}
