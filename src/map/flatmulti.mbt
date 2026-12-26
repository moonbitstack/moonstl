///|
/// A multimap held as a sorted array: the keys are in order, and the values of
/// one key are in order among themselves as well, so `range` and `first` walk
/// the pairs in the order a reader expects.
///
/// ```mbt check
/// test {
///   let map : @map.SortedMultiMap[Int32, String] = @map.SortedMultiMap::new()
///   map.insert(2, "b")
///   map.insert(1, "a")
///   map.insert(1, "b")
///   @test.assert_eq(map.first(), Some((1, "a")))
///   @test.assert_eq(map.get(1), ["a", "b"])
/// }
/// ```
pub struct SortedMultiMap[K, V] {
  entries : Array[(K, V)]
}

///|
/// A sorted multiset is a sorted multimap whose values carry no information.
pub type SortedMultiSet[K] = SortedMultiMap[K, Unit]

///|
/// An empty multimap that keeps its entries in key order.
pub fn[K, V] SortedMultiMap::new() -> SortedMultiMap[K, V] {
  { entries: [], }
}

///|
fn[K : Compare, V : Compare] SortedMultiMap::locate(
  self : SortedMultiMap[K, V],
  key : K,
  value : V,
) -> Int32 {
  let mut low = 0
  let mut high = self.entries.length()
  while low < high {
    let mid = (low + high) / 2
    let entry = self.entries[mid]
    let order = if entry.0.compare(key) == 0 {
      entry.1.compare(value)
    } else {
      entry.0.compare(key)
    }
    if order < 0 {
      low = mid + 1
    } else {
      high = mid
    }
  }
  low
}

///|
fn[K : Compare, V] SortedMultiMap::lower_bound(
  self : SortedMultiMap[K, V],
  key : K,
) -> Int32 {
  let mut low = 0
  let mut high = self.entries.length()
  while low < high {
    let mid = (low + high) / 2
    if self.entries[mid].0.compare(key) < 0 {
      low = mid + 1
    } else {
      high = mid
    }
  }
  low
}

///|
/// Adds `value` under `key`; the entry goes where key order puts it, and equal keys keep the values in the order they were added.
pub fn[K : Compare, V : Compare] SortedMultiMap::insert(
  self : SortedMultiMap[K, V],
  key : K,
  value : V,
) -> Unit {
  let at = self.locate(key, value)
  self.entries.insert(at, (key, value))
}

///|
/// The values of `key`, in order.
pub fn[K : Compare, V] SortedMultiMap::get(
  self : SortedMultiMap[K, V],
  key : K,
) -> Array[V] {
  let values : Array[V] = []
  let mut at = self.lower_bound(key)
  while at < self.entries.length() && self.entries[at].0.compare(key) == 0 {
    values.push(self.entries[at].1)
    at = at + 1
  }
  values
}

///|
/// Whether `key` has at least one value.
pub fn[K : Compare, V] SortedMultiMap::contains(
  self : SortedMultiMap[K, V],
  key : K,
) -> Bool {
  let at = self.lower_bound(key)
  at < self.entries.length() && self.entries[at].0.compare(key) == 0
}

///|
/// Drops the values of `key` and returns them.
pub fn[K : Compare, V] SortedMultiMap::remove(
  self : SortedMultiMap[K, V],
  key : K,
) -> Array[V] {
  let values : Array[V] = []
  let start = self.lower_bound(key)
  let mut end = start
  while end < self.entries.length() && self.entries[end].0.compare(key) == 0 {
    values.push(self.entries[end].1)
    end = end + 1
  }
  let mut write = start
  let mut read = end
  while read < self.entries.length() {
    self.entries[write] = self.entries[read]
    write = write + 1
    read = read + 1
  }
  while self.entries.length() > write {
    let _ = self.entries.pop()
  }
  values
}

///|
/// The pairs whose keys fall in `start` up to `end`, both included.
pub fn[K : Compare, V] SortedMultiMap::range(
  self : SortedMultiMap[K, V],
  start~ : K,
  end~ : K,
) -> Iter[(K, V)] {
  let from = self.lower_bound(start)
  let mut cursor = from
  Iter::Iter(() => {
    if cursor >= self.entries.length() ||
      self.entries[cursor].0.compare(end) > 0 {
      None
    } else {
      let entry = self.entries[cursor]
      cursor = cursor + 1
      Some(entry)
    }
  })
}

///|
/// The smallest entry, or `None` when the map is empty.
pub fn[K, V] SortedMultiMap::first(self : SortedMultiMap[K, V]) -> (K, V)? {
  self.entries.get(0)
}

///|
/// The largest entry, or `None` when the map is empty.
pub fn[K, V] SortedMultiMap::last(self : SortedMultiMap[K, V]) -> (K, V)? {
  self.entries.get(self.entries.length() - 1)
}

///|
/// Removes and returns the smallest entry.
pub fn[K, V] SortedMultiMap::pop_first(self : SortedMultiMap[K, V]) -> (K, V)? {
  if self.entries.length() == 0 {
    None
  } else {
    Some(self.entries.remove(0))
  }
}

///|
/// Removes and returns the largest entry.
pub fn[K, V] SortedMultiMap::pop_last(self : SortedMultiMap[K, V]) -> (K, V)? {
  self.entries.pop()
}

///|
/// Every entry in key order, and within one key in the order the values were added.
pub fn[K, V] SortedMultiMap::iter(self : SortedMultiMap[K, V]) -> Iter[(K, V)] {
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= self.entries.length() {
      None
    } else {
      let entry = self.entries[cursor]
      cursor = cursor + 1
      Some(entry)
    }
  })
}

///|
/// How many entries, counting one per value, the map holds.
pub fn[K, V] SortedMultiMap::length(self : SortedMultiMap[K, V]) -> Int32 {
  self.entries.length()
}

///|
/// The number of distinct keys.
pub fn[K : Compare, V] SortedMultiMap::key_count(
  self : SortedMultiMap[K, V],
) -> Int32 {
  let mut count = 0
  let mut at = 0
  while at < self.entries.length() {
    count = count + 1
    let key = self.entries[at].0
    while at < self.entries.length() && self.entries[at].0.compare(key) == 0 {
      at = at + 1
    }
  }
  count
}

///|
/// Whether no value is stored under any key.
pub fn[K, V] SortedMultiMap::is_empty(self : SortedMultiMap[K, V]) -> Bool {
  self.entries.length() == 0
}

///|
/// Removes every entry.
pub fn[K, V] SortedMultiMap::clear(self : SortedMultiMap[K, V]) -> Unit {
  self.entries.clear()
}

///|
/// A copy that owns its array: a change to either multimap is invisible to the other.
pub fn[K, V] SortedMultiMap::copy(
  self : SortedMultiMap[K, V],
) -> SortedMultiMap[K, V] {
  { entries: self.entries.copy(), }
}

///|
/// Every entry in key order, as a new array.
pub fn[K, V] SortedMultiMap::to_array(
  self : SortedMultiMap[K, V],
) -> Array[(K, V)] {
  self.entries.copy()
}

///|
pub impl[K : Eq, V : Eq] Eq for SortedMultiMap[K, V] with fn equal(self, other) {
  self.entries == other.entries
}

///|
pub extend SortedMultiMap with Eq::{equal, not_equal}

///|
pub impl[K : Show, V : Show] Show for SortedMultiMap[K, V] with fn output(
  self,
  logger,
) {
  logger.write_string("{")
  for i, entry in self.entries {
    if i > 0 {
      logger.write_string(", ")
    }
    entry.0.output(logger)
    logger.write_string(": ")
    entry.1.output(logger)
  }
  logger.write_string("}")
}

///|
pub extend SortedMultiMap with Show::{to_string, output}
