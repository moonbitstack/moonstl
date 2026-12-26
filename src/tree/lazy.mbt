///|
/// A segment tree that also accepts a range update: a tag is applied to a whole
/// cover of a range and pushed down only when a later query or a partial update
/// has to look inside. `apply` says what a tag does to an aggregate, `compose`
/// merges an older tag into a newer one, and `none` is the tag that does
/// nothing.
///
/// ```mbt check
/// test {
///   let tree : @tree.LazySegmentTree[Int32, Int32] = @tree.LazySegmentTree::from_array(
///     [1, 1, 1, 1],
///     op=(a, b) => a + b,
///     identity=0,
///     apply=(tag, value, span) => value + tag * span,
///     compose=(older, newer) => older + newer,
///     none=0,
///   )
///   tree.range_update(1, 3, 5)
///   assert_true(tree.query(0, 4) == 14)
///   assert_true(tree.query(1, 2) == 6)
/// }
/// ```
pub struct LazySegmentTree[T, F] {
  op : (T, T) -> T
  identity : T
  apply : (F, T, Int32) -> T
  compose : (F, F) -> F
  none : F
  size : Int32
  nodes : Array[T]
  tags : Array[F]
}

///|
/// An empty tree of `length` leaves, each holding `identity`, ready for range updates.
pub fn[T, F] LazySegmentTree::new(
  length~ : Int32,
  op~ : (T, T) -> T,
  identity~ : T,
  apply~ : (F, T, Int32) -> T,
  compose~ : (F, F) -> F,
  none~ : F,
) -> LazySegmentTree[T, F] {
  let size = segment_size(if length < 1 { 1 } else { length })
  let nodes : Array[T] = []
  let tags : Array[F] = []
  for _ in 0..<(2 * size) {
    nodes.push(identity)
    tags.push(none)
  }
  { op, identity, apply, compose, none, size, nodes, tags, }
}

///|
/// A tree over the values written out, with the range update the other arguments describe.
pub fn[T, F] LazySegmentTree::from_array(
  values : ArrayView[T],
  op~ : (T, T) -> T,
  identity~ : T,
  apply~ : (F, T, Int32) -> T,
  compose~ : (F, F) -> F,
  none~ : F,
) -> LazySegmentTree[T, F] {
  let tree : LazySegmentTree[T, F] = LazySegmentTree::new(
    length=values.length(),
    op~,
    identity~,
    apply~,
    compose~,
    none~,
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
/// How many elements the subtree rooted at `node` covers, which is what a tag
/// has to know to update an aggregate that is not length-independent.
fn[T, F] LazySegmentTree::span_of(
  self : LazySegmentTree[T, F],
  node : Int32,
) -> Int32 {
  let mut span = self.size
  let mut at = node
  while at > 1 {
    span = span / 2
    at = at / 2
  }
  span
}

///|
fn[T, F] LazySegmentTree::push_down(
  self : LazySegmentTree[T, F],
  node : Int32,
) -> Unit {
  let tag = self.tags[node]
  if node < self.size {
    self.tags[2 * node] = (self.compose)(self.tags[2 * node], tag)
    self.tags[2 * node + 1] = (self.compose)(self.tags[2 * node + 1], tag)
    self.nodes[2 * node] = (self.apply)(
      tag,
      self.nodes[2 * node],
      self.span_of(node * 2),
    )
    self.nodes[2 * node + 1] = (self.apply)(
      tag,
      self.nodes[2 * node + 1],
      self.span_of(node * 2 + 1),
    )
  }
  self.tags[node] = self.none
}

///|
fn[T, F] LazySegmentTree::update_range(
  self : LazySegmentTree[T, F],
  node : Int32,
  node_start : Int32,
  node_end : Int32,
  start : Int32,
  end : Int32,
  tag : F,
) -> Unit {
  if end <= node_start || node_end <= start {
    return
  }
  if start <= node_start && node_end <= end {
    self.nodes[node] = (self.apply)(
      tag,
      self.nodes[node],
      node_end - node_start,
    )
    self.tags[node] = (self.compose)(self.tags[node], tag)
    return
  }
  self.push_down(node)
  let mid = (node_start + node_end) / 2
  self.update_range(2 * node, node_start, mid, start, end, tag)
  self.update_range(2 * node + 1, mid, node_end, start, end, tag)
  self.nodes[node] = (self.op)(self.nodes[2 * node], self.nodes[2 * node + 1])
}

///|
/// Applies `update` to every leaf from `start` up to `end`, leaving the answer to any later query correct.
pub fn[T, F] LazySegmentTree::range_update(
  self : LazySegmentTree[T, F],
  start : Int32,
  end : Int32,
  tag : F,
) -> Unit {
  let lo = if start < 0 { 0 } else { start }
  let hi = if end > self.size { self.size } else { end }
  if lo < hi {
    self.update_range(1, 0, self.size, lo, hi, tag)
  }
}

///|
fn[T, F] LazySegmentTree::collect(
  self : LazySegmentTree[T, F],
  node : Int32,
  node_start : Int32,
  node_end : Int32,
  start : Int32,
  end : Int32,
  acc : T,
) -> T {
  if end <= node_start || node_end <= start {
    return acc
  }
  if start <= node_start && node_end <= end {
    return (self.op)(acc, self.nodes[node])
  }
  self.push_down(node)
  let mid = (node_start + node_end) / 2
  let left = self.collect(2 * node, node_start, mid, start, end, acc)
  self.collect(2 * node + 1, mid, node_end, start, end, left)
}

///|
/// The combination of the leaves from `start` up to `end`, with the updates that cover them already applied.
pub fn[T, F] LazySegmentTree::query(
  self : LazySegmentTree[T, F],
  start : Int32,
  end : Int32,
) -> T {
  let lo = if start < 0 { 0 } else { start }
  let hi = if end > self.size { self.size } else { end }
  if lo >= hi {
    return self.identity
  }
  self.collect(1, 0, self.size, lo, hi, self.identity)
}

///|
/// The value at `index` after the updates that cover it, or `None` past the last leaf.
pub fn[T, F] LazySegmentTree::get(
  self : LazySegmentTree[T, F],
  index : Int32,
) -> T? {
  if index < 0 || index >= self.size {
    None
  } else {
    Some(self.query(index, index + 1))
  }
}

///|
/// Replaces the value at `index`, keeping the updates that cover it.
pub fn[T, F] LazySegmentTree::set(
  self : LazySegmentTree[T, F],
  index : Int32,
  value : T,
) -> Bool {
  if index < 0 || index >= self.size {
    return false
  }
  self.update_range(1, 0, self.size, index, index + 1, self.none)
  let mut at = self.size + index
  self.nodes[at] = value
  while at > 1 {
    at = at / 2
    self.push_down(at)
    self.nodes[at] = (self.op)(self.nodes[2 * at], self.nodes[2 * at + 1])
  }
  true
}
