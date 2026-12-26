///|
/// A Fenwick tree: `tree[i]` holds the sum of the `i & -i` elements that end at
/// `i`, so a prefix sum reads one path to zero and an update writes one path to
/// the end. Both are O(log n) with small constants, which is why it beats a
/// segment tree for sums that only ever grow at a point.
///
/// ```mbt check
/// test {
///   let fenwick : @tree.Fenwick[Int32] = @tree.Fenwick::new(length=5)
///   fenwick.add(0, 3)
///   fenwick.add(2, 4)
///   assert_true(fenwick.prefix_sum(3) == 7)
///   assert_true(fenwick.range_sum(1, 3) == 4)
///   let _ = fenwick.set(0, 10)
///   assert_true(fenwick.get(0) == Some(10))
///   assert_true(fenwick.lower_bound(5) == Some(0))
/// }
/// ```
pub struct Fenwick[T] {
  tree : Array[T]
  values : Array[T]
  length_ : Int32
}

///|
/// A Fenwick tree of `length` zeros.
pub fn[T : Default] Fenwick::new(length~ : Int32) -> Fenwick[T] {
  let size = if length < 0 { 0 } else { length }
  let tree : Array[T] = []
  let values : Array[T] = []
  for _ in 0..<size {
    tree.push(Default::default())
    values.push(Default::default())
  }
  { tree, values, length_: size, }
}

///|
/// A Fenwick tree over the values written out, with the prefix sums ready.
pub fn[T : Add + Sub + Default] Fenwick::from_array(
  values : ArrayView[T],
) -> Fenwick[T] {
  let fenwick : Fenwick[T] = Fenwick::new(length=values.length())
  for i in 0..<values.length() {
    let _ = fenwick.set(i, values[i])
  }
  fenwick
}

///|
/// Adds `delta` at `index`, which is the one point update a Fenwick tree supports.
pub fn[T : Add] Fenwick::add(
  self : Fenwick[T],
  index : Int32,
  delta : T,
) -> Unit {
  if index < 0 || index >= self.length_ {
    return
  }
  self.values[index] = self.values[index] + delta
  let mut at = index + 1
  while at <= self.length_ {
    self.tree[at - 1] = self.tree[at - 1] + delta
    at = at + (at & -at)
  }
}

///|
/// The sum of the first `end` elements.
pub fn[T : Add + Default] Fenwick::prefix_sum(
  self : Fenwick[T],
  end : Int32,
) -> T {
  let stop = if end > self.length_ {
    self.length_
  } else if end < 0 {
    0
  } else {
    end
  }
  let mut acc = Default::default()
  let mut at = stop
  while at > 0 {
    acc = acc + self.tree[at - 1]
    at = at - (at & -at)
  }
  acc
}

///|
/// The sum of `[start, end)`.
pub fn[T : Add + Sub + Default] Fenwick::range_sum(
  self : Fenwick[T],
  start : Int32,
  end : Int32,
) -> T {
  self.prefix_sum(end) - self.prefix_sum(start)
}

///|
/// The value at `index`, or `None` past the last one.
pub fn[T] Fenwick::get(self : Fenwick[T], index : Int32) -> T? {
  if index < 0 || index >= self.length_ {
    None
  } else {
    Some(self.values[index])
  }
}

///|
/// Replaces the value at `index` by adding the difference, so the prefix sums stay right.
pub fn[T : Add + Sub] Fenwick::set(
  self : Fenwick[T],
  index : Int32,
  value : T,
) -> Bool {
  match self.get(index) {
    Some(old) => {
      self.add(index, value - old)
      true
    }
    None => false
  }
}

///|
/// How many positions the tree covers.
pub fn[T] Fenwick::length(self : Fenwick[T]) -> Int32 {
  self.length_
}

///|
/// The first index whose prefix sum is strictly greater than `target`, which is
/// how a Fenwick tree answers "where does this weight get spent" while every
/// value stays non-negative. `None` when the whole tree does not reach it.
pub fn[T : Sub + Compare] Fenwick::lower_bound(
  self : Fenwick[T],
  target : T,
) -> Int32? {
  let mut position = 0
  let mut remaining = target
  let mut step = 1
  while step * 2 <= self.length_ {
    step = step * 2
  }
  let mut span = step
  while span > 0 {
    let next = position + span
    if next <= self.length_ && self.tree[next - 1] <= remaining {
      remaining = remaining - self.tree[next - 1]
      position = next
    }
    span = span / 2
  }
  if position >= self.length_ {
    None
  } else {
    Some(position)
  }
}
