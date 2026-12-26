///|
/// A map from a key to a list of values: one entry per key, and the values of a
/// key keep the order they were inserted in.
///
/// ```mbt check
/// test {
///   let map : @map.MultiMap[String, Int32] = @map.MultiMap::new()
///   map.insert("a", 1)
///   map.insert("a", 2)
///   @test.assert_eq(map.get("a"), [1, 2])
///   @test.assert_eq(map.length(), 2)
///   @test.assert_eq(map.key_count(), 1)
/// }
/// ```
pub struct MultiMap[K, V] {
  map : IndexMap[K, Array[V]]
  mut total : Int32
}

///|
/// A multiset is a multimap whose values carry no information.
pub type MultiSet[K] = MultiMap[K, Unit]

///|
/// A multimap with room for `capacity` values, its key table laid out from `hash_seed`.
pub fn[K, V] MultiMap::new(
  capacity~ : Int32 = 0,
  hash_seed~ : Int32 = @spec.hash_seed(),
) -> MultiMap[K, V] {
  { map: IndexMap::new(capacity~, hash_seed~), total: 0, }
}

///|
/// Adds `value` under `key`, keeping the values of a key in the order they were added.
pub fn[K : Hash + Eq, V] MultiMap::insert(
  self : MultiMap[K, V],
  key : K,
  value : V,
) -> Unit {
  match self.map.get(key) {
    Some(values) => values.push(value)
    None => {
      let values : Array[V] = [value]
      let _ = self.map.set(key, values)
    }
  }
  self.total = self.total + 1
}

///|
/// The values of `key`, in insertion order. The array is a copy, so a caller
/// cannot write into the map through it.
pub fn[K : Hash + Eq, V] MultiMap::get(
  self : MultiMap[K, V],
  key : K,
) -> Array[V] {
  match self.map.get(key) {
    Some(values) => values.copy()
    None => []
  }
}

///|
/// The values under `key`, in the order they were added; a key that is absent yields nothing.
pub fn[K : Hash + Eq, V] MultiMap::iter_values(
  self : MultiMap[K, V],
  key : K,
) -> Iter[V] {
  let values = self.get(key)
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= values.length() {
      None
    } else {
      let value = values[cursor]
      cursor = cursor + 1
      Some(value)
    }
  })
}

///|
/// Whether `key` has at least one value.
pub fn[K : Hash + Eq, V] MultiMap::contains(
  self : MultiMap[K, V],
  key : K,
) -> Bool {
  self.map.contains(key)
}

///|
/// Whether `value` is one of the values under `key`.
pub fn[K : Hash + Eq, V : Eq] MultiMap::contains_entry(
  self : MultiMap[K, V],
  key : K,
  value : V,
) -> Bool {
  match self.map.get(key) {
    Some(values) => values.contains(value)
    None => false
  }
}

///|
/// Drops every value of `key` and returns them.
pub fn[K : Hash + Eq, V] MultiMap::remove(
  self : MultiMap[K, V],
  key : K,
) -> Array[V] {
  match self.map.remove(key) {
    Some(values) => {
      self.total = self.total - values.length()
      values
    }
    None => []
  }
}

///|
/// Drops one occurrence of `value` under `key`.
pub fn[K : Hash + Eq, V : Eq] MultiMap::remove_entry(
  self : MultiMap[K, V],
  key : K,
  value : V,
) -> Bool {
  match self.map.get(key) {
    Some(values) => {
      let at = values.search_by(v => v == value)
      guard at is Some(at) else { return false }
      let _ = values.remove(at)
      self.total = self.total - 1
      if values.length() == 0 {
        let _ = self.map.remove(key)
      }
      true
    }
    None => false
  }
}

///|
/// The number of values held, counting repeats.
pub fn[K, V] MultiMap::length(self : MultiMap[K, V]) -> Int32 {
  self.total
}

///|
/// The number of distinct keys.
pub fn[K, V] MultiMap::key_count(self : MultiMap[K, V]) -> Int32 {
  self.map.length()
}

///|
/// Whether no value is stored under any key.
pub fn[K, V] MultiMap::is_empty(self : MultiMap[K, V]) -> Bool {
  self.total == 0
}

///|
/// Every pair, key by key, the values of a key in insertion order.
pub fn[K, V] MultiMap::iter(self : MultiMap[K, V]) -> Iter[(K, V)] {
  let entries = self.map.to_array()
  let mut key_at = 0
  let mut value_at = 0
  Iter::Iter(() => {
    while key_at < entries.length() {
      let (key, values) = entries[key_at]
      if value_at < values.length() {
        let value = values[value_at]
        value_at = value_at + 1
        return Some((key, value))
      }
      key_at = key_at + 1
      value_at = 0
    }
    None
  })
}

///|
/// Every value paired with its key, in key order and then in the order the values were added.
pub fn[K, V] MultiMap::iter2(self : MultiMap[K, V]) -> Iter2[K, V] {
  let walk = self.iter()
  Iter2(Iter::Iter(() => walk.next(), size_hint=self.total))
}

///|
/// The keys in the order they were first added.
pub fn[K, V] MultiMap::keys(self : MultiMap[K, V]) -> Iter[K] {
  self.map.keys()
}

///|
/// Removes every key and every value.
pub fn[K, V] MultiMap::clear(self : MultiMap[K, V]) -> Unit {
  self.map.clear()
  self.total = 0
}

///|
/// A copy that owns its arrays: a change to either multimap is invisible to the other.
pub fn[K : Hash + Eq, V] MultiMap::copy(
  self : MultiMap[K, V],
) -> MultiMap[K, V] {
  let result : MultiMap[K, V] = MultiMap::new()
  for (key, values) in self.map.iter() {
    result.total = result.total + values.length()
    let _ = result.map.set(key, values.copy())
  }
  result
}

///|
pub impl[K : Eq, V : Eq] Eq for MultiMap[K, V] with fn equal(self, other) {
  self.map.equal(other.map)
}

///|
pub extend MultiMap with Eq::{equal, not_equal}

///|
pub impl[K : Show, V : Show] Show for MultiMap[K, V] with fn output(
  self,
  logger,
) {
  logger.write_string("{")
  let mut first = true
  for (key, values) in self.map.iter() {
    if !first {
      logger.write_string(", ")
    }
    first = false
    key.output(logger)
    logger.write_string(": [")
    for i, value in values {
      if i > 0 {
        logger.write_string(", ")
      }
      value.output(logger)
    }
    logger.write_string("]")
  }
  logger.write_string("}")
}

///|
pub extend MultiMap with Show::{to_string, output}
