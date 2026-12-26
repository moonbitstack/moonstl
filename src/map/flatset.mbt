///|
/// A set held as a sorted array of elements, the companion of `FlatMap`.
///
/// ```mbt check
/// test {
///   let set : @map.FlatSet[Int32] = @map.FlatSet::new()
///   @test.assert_eq(set.insert(3), true)
///   @test.assert_eq(set.insert(3), false)
///   @test.assert_eq(set.get_index(0), Some(3))
/// }
/// ```
pub struct FlatSet[K] {
  keys : Array[K]
}

///|
/// An empty set whose values live in one sorted run, with room for `capacity` of them.
pub fn[K] FlatSet::new(capacity~ : Int32 = 0) -> FlatSet[K] {
  let keys : Array[K] = []
  if capacity > 0 {
    keys.reserve_capacity(capacity)
  }
  { keys, }
}

///|
/// A set holding the values written out, in order and without repeats.
pub fn[K : Compare] FlatSet::from_array(values : ArrayView[K]) -> FlatSet[K] {
  let sorted = values.to_owned()
  sorted.sort()
  let set : FlatSet[K] = FlatSet::new(capacity=sorted.length())
  for value in sorted {
    let _ = set.insert(value)
  }
  set
}

///|
/// Where `key` is, or where it would be inserted.
pub fn[K : Compare] FlatSet::index_of(
  self : FlatSet[K],
  key : K,
) -> Result[Int32, Int32] {
  let at = lower_bound(self.keys, key)
  if at < self.keys.length() && self.keys[at].compare(key) == 0 {
    Ok(at)
  } else {
    Err(at)
  }
}

///|
/// Adds the element and reports whether it was new.
pub fn[K : Compare] FlatSet::insert(self : FlatSet[K], key : K) -> Bool {
  match self.index_of(key) {
    Ok(_) => false
    Err(at) => {
      self.keys.insert(at, key)
      true
    }
  }
}

///|
/// Whether `value` is in the set; the lookup is a binary search over the sorted run.
pub fn[K : Compare] FlatSet::contains(self : FlatSet[K], key : K) -> Bool {
  self.index_of(key) is Ok(_)
}

///|
/// Removes `value`, closing the gap in the run, and reports whether it was there.
pub fn[K : Compare] FlatSet::remove(self : FlatSet[K], key : K) -> Bool {
  match self.index_of(key) {
    Ok(at) => {
      let _ = self.keys.remove(at)
      true
    }
    Err(_) => false
  }
}

///|
/// The value at position `index` in order, or `None` when the position is past the last one.
pub fn[K] FlatSet::get_index(self : FlatSet[K], index : Int32) -> K? {
  self.keys.get(index)
}

///|
/// The values from `start` up to `end`, in order.
pub fn[K : Compare] FlatSet::range(
  self : FlatSet[K],
  start~ : K,
  end~ : K,
) -> Iter[K] {
  let mut cursor = lower_bound(self.keys, start)
  Iter::Iter(() => {
    if cursor >= self.keys.length() || self.keys[cursor].compare(end) > 0 {
      None
    } else {
      let key = self.keys[cursor]
      cursor = cursor + 1
      Some(key)
    }
  })
}

///|
/// The smallest value, or `None` when the set is empty.
pub fn[K] FlatSet::first(self : FlatSet[K]) -> K? {
  self.keys.get(0)
}

///|
/// The largest value, or `None` when the set is empty.
pub fn[K] FlatSet::last(self : FlatSet[K]) -> K? {
  self.keys.get(self.keys.length() - 1)
}

///|
/// Removes and returns the smallest value.
pub fn[K] FlatSet::pop_first(self : FlatSet[K]) -> K? {
  if self.keys.length() == 0 {
    None
  } else {
    Some(self.keys.remove(0))
  }
}

///|
/// Removes and returns the largest value.
pub fn[K] FlatSet::pop_last(self : FlatSet[K]) -> K? {
  self.keys.pop()
}

///|
/// The values in order.
pub fn[K] FlatSet::iter(self : FlatSet[K]) -> Iter[K] {
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= self.keys.length() {
      None
    } else {
      let key = self.keys[cursor]
      cursor = cursor + 1
      Some(key)
    }
  })
}

///|
/// The values in order, as a new array.
pub fn[K] FlatSet::to_array(self : FlatSet[K]) -> Array[K] {
  self.keys.copy()
}

///|
/// How many values the set holds.
pub fn[K] FlatSet::length(self : FlatSet[K]) -> Int32 {
  self.keys.length()
}

///|
/// How many values the run has room for before it grows.
pub fn[K] FlatSet::capacity(self : FlatSet[K]) -> Int32 {
  self.keys.capacity()
}

///|
/// Makes room for `capacity` values in one allocation.
pub fn[K] FlatSet::reserve_capacity(
  self : FlatSet[K],
  capacity~ : Int32,
) -> Unit {
  self.keys.reserve_capacity(capacity)
}

///|
/// Releases the room past the last value.
pub fn[K] FlatSet::shrink_to_fit(self : FlatSet[K]) -> Unit {
  self.keys.shrink_to_fit()
}

///|
/// Whether the set holds no value.
pub fn[K] FlatSet::is_empty(self : FlatSet[K]) -> Bool {
  self.keys.length() == 0
}

///|
/// Removes every value, keeping the room the run has.
pub fn[K] FlatSet::clear(self : FlatSet[K]) -> Unit {
  self.keys.clear()
}

///|
/// A copy that owns its array: a change to either set is invisible to the other.
pub fn[K] FlatSet::copy(self : FlatSet[K]) -> FlatSet[K] {
  { keys: self.keys.copy(), }
}

///|
pub impl[K : Eq] Eq for FlatSet[K] with fn equal(self, other) {
  self.keys == other.keys
}

///|
pub extend FlatSet with Eq::{equal, not_equal}

///|
pub impl[K : Show] Show for FlatSet[K] with fn output(self, logger) {
  logger.write_string("{")
  for i, key in self.keys {
    if i > 0 {
      logger.write_string(", ")
    }
    key.output(logger)
  }
  logger.write_string("}")
}

///|
pub extend FlatSet with Show::{to_string, output}
