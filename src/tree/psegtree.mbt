///|
/// Versioned (persistent) point-update segment tree supporting range-sum and order-statistic queries.
pub struct PersistentSegmentTree {
  len : Int32
  left : Array[Int32]
  right : Array[Int32]
  sums : Array[Int32]
  roots : Array[Int32]
}

///|
pub fn PersistentSegmentTree::new(
  len : Int32,
) -> PersistentSegmentTree raise @spec.Refused {
  if len <= 0 {
    raise @spec.Refused::Capacity(got=len)
  }
  // Node 0 acts as the persistent empty sentinel.
  { len, left: [0], right: [0], sums: [0], roots: [0], }
}

///|
pub fn PersistentSegmentTree::length(self : PersistentSegmentTree) -> Int32 {
  self.len
}

///|
pub fn PersistentSegmentTree::version_count(
  self : PersistentSegmentTree,
) -> Int32 {
  self.roots.length()
}

///|
pub fn PersistentSegmentTree::root_at(
  self : PersistentSegmentTree,
  version : Int32,
) -> Int32? {
  if version < 0 || version >= self.roots.length() {
    None
  } else {
    Some(self.roots[version])
  }
}

///|
fn PersistentSegmentTree::alloc(
  self : PersistentSegmentTree,
  l : Int32,
  r : Int32,
  s : Int32,
) -> Int32 {
  let id = self.sums.length()
  self.left.push(l)
  self.right.push(r)
  self.sums.push(s)
  id
}

///|
fn PersistentSegmentTree::update_rec(
  self : PersistentSegmentTree,
  node : Int32,
  nl : Int32,
  nr : Int32,
  pos : Int32,
  delta : Int32,
) -> Int32 {
  let cloned = self.alloc(
    self.left[node],
    self.right[node],
    self.sums[node] + delta,
  )
  if nr - nl == 1 {
    return cloned
  }
  let mid = (nl + nr) / 2
  if pos < mid {
    self.left[cloned] = self.update_rec(self.left[node], nl, mid, pos, delta)
  } else {
    self.right[cloned] = self.update_rec(self.right[node], mid, nr, pos, delta)
  }
  cloned
}

///|
/// Creates a new version from `root` with `a[pos] += delta`, returning the new root id.
pub fn PersistentSegmentTree::add(
  self : PersistentSegmentTree,
  root : Int32,
  pos : Int32,
  delta : Int32,
) -> Int32 {
  let next_root = if pos >= 0 && pos < self.len {
    self.update_rec(root, 0, self.len, pos, delta)
  } else {
    root
  }
  self.roots.push(next_root)
  next_root
}

///|
fn PersistentSegmentTree::query_rec(
  self : PersistentSegmentTree,
  node : Int32,
  nl : Int32,
  nr : Int32,
  ql : Int32,
  qr : Int32,
) -> Int32 {
  if node == 0 || ql >= nr || qr <= nl {
    return 0
  }
  if ql <= nl && nr <= qr {
    return self.sums[node]
  }
  let mid = (nl + nr) / 2
  self.query_rec(self.left[node], nl, mid, ql, qr) +
  self.query_rec(self.right[node], mid, nr, ql, qr)
}

///|
/// Queries half-open sum `[l, r)` at version `root`.
pub fn PersistentSegmentTree::range_sum(
  self : PersistentSegmentTree,
  root : Int32,
  l : Int32,
  r : Int32,
) -> Int32 {
  if l >= r {
    return 0
  }
  self.query_rec(root, 0, self.len, l, r)
}

///|
fn PersistentSegmentTree::kth_rec(
  self : PersistentSegmentTree,
  u : Int32,
  v : Int32,
  nl : Int32,
  nr : Int32,
  k : Int32,
) -> Int32 {
  if nr - nl == 1 {
    return nl
  }
  let mid = (nl + nr) / 2
  let left_cnt = self.sums[self.left[v]] - self.sums[self.left[u]]
  if k < left_cnt {
    self.kth_rec(self.left[u], self.left[v], nl, mid, k)
  } else {
    self.kth_rec(self.right[u], self.right[v], mid, nr, k - left_cnt)
  }
}

///|
/// Finds the 0-indexed `k`-th smallest position in the difference `root_r - root_l`.
pub fn PersistentSegmentTree::kth_smallest(
  self : PersistentSegmentTree,
  root_l : Int32,
  root_r : Int32,
  k : Int32,
) -> Int32? {
  let total = self.sums[root_r] - self.sums[root_l]
  if k < 0 || k >= total {
    return None
  }
  Some(self.kth_rec(root_l, root_r, 0, self.len, k))
}
