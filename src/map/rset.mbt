///|
/// A set of spans: the companion of `RangeMap` with no value to carry.
///
/// ```mbt check
/// test {
///   let set : @map.RangeSet[Int32] = @map.RangeSet::new()
///   set.insert(start=0, end=5)
///   set.insert(start=5, end=9)
///   @test.assert_eq(set.contains(7), true)
///   @test.assert_eq(set.contains(9), false)
///   @test.assert_eq(set.length(), 1)
/// }
/// ```
pub struct RangeSet[K] {
  mut ranges : Array[(K, K)]
  overlap : Overlap
}

///|
/// An empty range set whose policy for an overlapping insert is `overlap`.
pub fn[K] RangeSet::new(overlap~ : Overlap = Overwrite) -> RangeSet[K] {
  { ranges: [], overlap, }
}

///|
fn[K : Compare] RangeSet::lower_pos(self : RangeSet[K], key : K) -> Int32 {
  let mut low = 0
  let mut high = self.ranges.length()
  while low < high {
    let mid = (low + high) / 2
    if self.ranges[mid].0.compare(key) < 0 {
      low = mid + 1
    } else {
      high = mid
    }
  }
  low
}

///|
/// Whether `key` is covered by a range.
pub fn[K : Compare] RangeSet::contains(self : RangeSet[K], key : K) -> Bool {
  let at = self.lower_pos(key)
  let candidate = if at < self.ranges.length() &&
    self.ranges[at].0.compare(key) == 0 {
    at
  } else if at > 0 {
    at - 1
  } else {
    return false
  }
  let (start, end) = self.ranges[candidate]
  start.compare(key) <= 0 && key.compare(end) < 0
}

///|
/// Adds the range from `start` up to `end`, merging it with the ranges it touches.
pub fn[K : Compare] RangeSet::insert(
  self : RangeSet[K],
  start~ : K,
  end~ : K,
) -> Unit raise @spec.Refused {
  if start.compare(end) >= 0 {
    return
  }
  let clash = self.overlapping(start~, end~)
  if clash.length() > 0 {
    match self.overlap {
      Refuse => raise @spec.Refused::Overlap
      KeepFirst => return
      Overwrite => ()
    }
  }
  let kept : Array[(K, K)] = []
  for (range_start, range_end) in self.ranges {
    if range_end.compare(start) <= 0 || range_start.compare(end) >= 0 {
      kept.push((range_start, range_end))
      continue
    }
    if range_start.compare(start) < 0 {
      kept.push((range_start, start))
    }
    if range_end.compare(end) > 0 {
      kept.push((end, range_end))
    }
  }
  let at = {
    let mut low = 0
    let mut high = kept.length()
    while low < high {
      let mid = (low + high) / 2
      if kept[mid].0.compare(start) < 0 {
        low = mid + 1
      } else {
        high = mid
      }
    }
    low
  }
  kept.insert(at, (start, end))
  let merged : Array[(K, K)] = []
  for range in kept {
    if merged.length() > 0 &&
      merged[merged.length() - 1].1.compare(range.0) == 0 {
      let (last_start, _) = merged[merged.length() - 1]
      merged[merged.length() - 1] = (last_start, range.1)
    } else {
      merged.push(range)
    }
  }
  self.ranges = merged
}

///|
/// The ranges that meet the span from `start` up to `end`, in order.
pub fn[K : Compare] RangeSet::overlapping(
  self : RangeSet[K],
  start~ : K,
  end~ : K,
) -> Array[(K, K)] {
  let found : Array[(K, K)] = []
  let from = if self.lower_pos(start) > 0 {
    self.lower_pos(start) - 1
  } else {
    0
  }
  for i in from..<self.ranges.length() {
    let (range_start, range_end) = self.ranges[i]
    if range_start.compare(end) >= 0 {
      break
    }
    if range_end.compare(start) > 0 {
      found.push((range_start, range_end))
    }
  }
  found
}

///|
/// Removes the span from `start` up to `end`, cutting the ranges that cover it.
pub fn[K : Compare] RangeSet::remove(
  self : RangeSet[K],
  start~ : K,
  end~ : K,
) -> Unit {
  if start.compare(end) >= 0 {
    return
  }
  let kept : Array[(K, K)] = []
  for (range_start, range_end) in self.ranges {
    if range_end.compare(start) <= 0 || range_start.compare(end) >= 0 {
      kept.push((range_start, range_end))
      continue
    }
    if range_start.compare(start) < 0 {
      kept.push((range_start, start))
    }
    if range_end.compare(end) > 0 {
      kept.push((end, range_end))
    }
  }
  self.ranges = kept
}

///|
/// The ranges, in order.
pub fn[K] RangeSet::ranges(self : RangeSet[K]) -> Iter[(K, K)] {
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= self.ranges.length() {
      None
    } else {
      let range = self.ranges[cursor]
      cursor = cursor + 1
      Some(range)
    }
  })
}

///|
/// The spans between one range and the next, in order.
pub fn[K] RangeSet::gaps(self : RangeSet[K]) -> Iter[(K, K)] {
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor + 1 >= self.ranges.length() {
      None
    } else {
      let gap = (self.ranges[cursor].1, self.ranges[cursor + 1].0)
      cursor = cursor + 1
      Some(gap)
    }
  })
}

///|
/// How many ranges the set holds.
pub fn[K] RangeSet::length(self : RangeSet[K]) -> Int32 {
  self.ranges.length()
}

///|
/// Whether the set holds no range.
pub fn[K] RangeSet::is_empty(self : RangeSet[K]) -> Bool {
  self.ranges.length() == 0
}

///|
/// Removes every range, keeping the overlap policy.
pub fn[K] RangeSet::clear(self : RangeSet[K]) -> Unit {
  self.ranges.clear()
}

///|
/// A copy that owns its array: a change to either set is invisible to the other.
pub fn[K] RangeSet::copy(self : RangeSet[K]) -> RangeSet[K] {
  { ranges: self.ranges.copy(), overlap: self.overlap, }
}

///|
pub impl[K : Eq] Eq for RangeSet[K] with fn equal(self, other) {
  self.ranges == other.ranges
}

///|
pub extend RangeSet with Eq::{equal, not_equal}

///|
pub impl[K : Show] Show for RangeSet[K] with fn output(self, logger) {
  logger.write_string("[")
  for i, range in self.ranges {
    if i > 0 {
      logger.write_string(", ")
    }
    logger.write_string("(")
    range.0.output(logger)
    logger.write_string("..")
    range.1.output(logger)
    logger.write_string(")")
  }
  logger.write_string("]")
}

///|
pub extend RangeSet with Show::{to_string, output}
