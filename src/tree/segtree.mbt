///|
/// The smallest power of two at least `n`, so leaves can be laid out at a fixed
/// offset.
fn segment_size(n : Int32) -> Int32 {
  let mut size = 1
  while size < n && size < 0x40000000 {
    size = size * 2
  }
  size
}

///|
/// A range aggregate over a fixed array: the leaves are the elements, an inner
/// node is `op` of its two children, and a query combines the O(log n) nodes
/// that cover a half-open range. The operation has to be associative, and
/// `identity` has to leave the other operand alone, which is what lets a query
/// start from nothing.
///
/// ```mbt check
/// test {
///   let tree : @tree.SegmentTree[Int32] = @tree.SegmentTree::from_array(
///     [3, 1, 4, 1, 5],
///     op=(a, b) => a + b,
///     identity=0,
///   )
///   assert_true(tree.query(0, 3) == 8)
///   assert_true(tree.query_all() == 14)
///   let _ = tree.set(1, 10)
///   assert_true(tree.query(0, 3) == 17)
///   assert_true(tree.first_where(x => x >= 17) == Some(2))
/// }
/// ```
pub struct SegmentTree[T] {
  op : (T, T) -> T
  identity : T
  size : Int32
  nodes : Array[T]
}

///|
/// A tree over `length` positions, every one of them `identity`.
pub fn[T] SegmentTree::new(
  length~ : Int32,
  op~ : (T, T) -> T,
  identity~ : T,
) -> SegmentTree[T] {
  let size = segment_size(if length < 1 { 1 } else { length })
  let nodes : Array[T] = []
  for _ in 0..<(2 * size) {
    nodes.push(identity)
  }
  { op, identity, size, nodes, }
}

///|
/// A tree over the values written out, combining them with `op` at construction.
pub fn[T] SegmentTree::from_array(
  values : ArrayView[T],
  op~ : (T, T) -> T,
  identity~ : T,
) -> SegmentTree[T] {
  let tree : SegmentTree[T] = SegmentTree::new(
    length=values.length(),
    op~,
    identity~,
  )
  for i in 0..<values.length() {
    tree.nodes[tree.size + i] = values[i]
  }
  let mut i = tree.size - 1
  while i >= 1 {
    tree.nodes[i] = (tree.op)(tree.nodes[2 * i], tree.nodes[2 * i + 1])
    i = i - 1
  }
  tree
}

///|
/// How many leaves the tree covers.
pub fn[T] SegmentTree::length(self : SegmentTree[T]) -> Int32 {
  self.size
}

///|
/// The value at `index`, or `None` past the last leaf.
pub fn[T] SegmentTree::get(self : SegmentTree[T], index : Int32) -> T? {
  if index < 0 || index >= self.size {
    None
  } else {
    Some(self.nodes[self.size + index])
  }
}

///|
/// Replaces the value at `index` and brings the nodes above it up to date; reports whether the index was in range.
pub fn[T] SegmentTree::set(
  self : SegmentTree[T],
  index : Int32,
  value : T,
) -> Bool {
  if index < 0 || index >= self.size {
    return false
  }
  let mut at = self.size + index
  self.nodes[at] = value
  while at > 1 {
    at = at / 2
    self.nodes[at] = (self.op)(self.nodes[2 * at], self.nodes[2 * at + 1])
  }
  true
}

///|
/// The aggregate over `[start, end)`, `identity` when the range is empty.
pub fn[T] SegmentTree::query(
  self : SegmentTree[T],
  start : Int32,
  end : Int32,
) -> T {
  let lo = if start < 0 { 0 } else { start }
  let hi = if end > self.size { self.size } else { end }
  if lo >= hi {
    return self.identity
  }
  let mut left = lo + self.size
  let mut right = hi + self.size
  let mut acc_left = self.identity
  let mut acc_right = self.identity
  while left < right {
    if left % 2 == 1 {
      acc_left = (self.op)(acc_left, self.nodes[left])
      left = left + 1
    }
    if right % 2 == 1 {
      right = right - 1
      acc_right = (self.op)(self.nodes[right], acc_right)
    }
    left = left / 2
    right = right / 2
  }
  (self.op)(acc_left, acc_right)
}

///|
/// The combination of every leaf, which is the answer to `query(0, length)`.
pub fn[T] SegmentTree::query_all(self : SegmentTree[T]) -> T {
  self.nodes[1]
}

///|
/// The first position whose prefix aggregate satisfies `predicate`, or `None`.
/// The descent relies on the predicate holding for a prefix once it holds for a
/// smaller one, which is what makes a segment tree able to answer "where does
/// this threshold get crossed" in O(log n).
pub fn[T] SegmentTree::first_where(
  self : SegmentTree[T],
  predicate : (T) -> Bool,
) -> Int32? {
  let mut acc = self.identity
  if !predicate((self.op)(acc, self.nodes[1])) {
    return None
  }
  let mut node = 1
  while node < self.size {
    let left = 2 * node
    let with_left = (self.op)(acc, self.nodes[left])
    if predicate(with_left) {
      node = left
    } else {
      acc = with_left
      node = left + 1
    }
  }
  Some(node - self.size)
}

///|
/// The last (largest) position `i` whose suffix aggregate `query(i, length)`
/// satisfies `predicate`, or `None`. Symmetric O(log n) right-to-left binary
/// search on the segment tree assuming `predicate` is monotone as suffixes
/// grow leftward.
pub fn[T] SegmentTree::last_where(
  self : SegmentTree[T],
  predicate : (T) -> Bool,
) -> Int32? {
  let mut acc = self.identity
  if !predicate((self.op)(self.nodes[1], acc)) {
    return None
  }
  let mut node = 1
  while node < self.size {
    let right = 2 * node + 1
    let with_right = (self.op)(self.nodes[right], acc)
    if predicate(with_right) {
      node = right
    } else {
      acc = with_right
      node = 2 * node
    }
  }
  Some(node - self.size)
}

///|
/// Largest `r` in `[left, length]` such that `predicate(query(left, r))` holds
/// (assuming `predicate(identity)` is `true` and monotone non-increasing in `r`).
pub fn[T] SegmentTree::max_right(
  self : SegmentTree[T],
  left : Int32,
  predicate : (T) -> Bool,
) -> Int32 {
  let lo = if left < 0 {
    0
  } else if left > self.size {
    self.size
  } else {
    left
  }
  if lo == self.size {
    return self.size
  }
  let mut l = lo + self.size
  let mut sm = self.identity
  while true {
    while l % 2 == 0 {
      l = l / 2
    }
    if !predicate((self.op)(sm, self.nodes[l])) {
      while l < self.size {
        l = 2 * l
        let cand = (self.op)(sm, self.nodes[l])
        if predicate(cand) {
          sm = cand
          l = l + 1
        }
      }
      return l - self.size
    }
    sm = (self.op)(sm, self.nodes[l])
    l = l + 1
    if (l & -l) == l {
      break
    }
  }
  self.size
}

///|
/// Smallest `l` in `[0, right]` such that `predicate(query(l, right))` holds
/// (assuming `predicate(identity)` is `true` and monotone non-decreasing in `l`).
pub fn[T] SegmentTree::min_left(
  self : SegmentTree[T],
  right : Int32,
  predicate : (T) -> Bool,
) -> Int32 {
  let hi = if right < 0 {
    0
  } else if right > self.size {
    self.size
  } else {
    right
  }
  if hi == 0 {
    return 0
  }
  let mut r = hi + self.size
  let mut sm = self.identity
  while true {
    r = r - 1
    while r > 1 && r % 2 == 1 {
      r = r / 2
    }
    if !predicate((self.op)(self.nodes[r], sm)) {
      while r < self.size {
        r = 2 * r + 1
        let cand = (self.op)(self.nodes[r], sm)
        if predicate(cand) {
          sm = cand
          r = r - 1
        }
      }
      return r + 1 - self.size
    }
    sm = (self.op)(self.nodes[r], sm)
    if (r & -r) == r {
      break
    }
  }
  0
}

///|
/// The leaves in order, as a new array.
pub fn[T] SegmentTree::to_array(self : SegmentTree[T]) -> Array[T] {
  let out : Array[T] = []
  for i in 0..<self.size {
    out.push(self.nodes[self.size + i])
  }
  out
}

///|
/// A copy that owns its nodes and the combining function: a change to either tree leaves the other alone.
pub fn[T] SegmentTree::copy(self : SegmentTree[T]) -> SegmentTree[T] {
  {
    op: self.op,
    identity: self.identity,
    size: self.size,
    nodes: self.nodes.copy(),
  }
}
