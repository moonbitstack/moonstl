///|
/// Additive group potential for weighted union-find: `val[x] - val[parent[x]]`.
pub(open) trait Potential: Eq {
  fn zero() -> Self
  fn add(Self, Self) -> Self
  fn sub(Self, Self) -> Self
}

///|
pub impl Potential for Int32 with fn zero() {
  0
}

///|
pub impl Potential for Int32 with fn add(a, b) {
  a + b
}

///|
pub impl Potential for Int32 with fn sub(a, b) {
  a - b
}

///|
pub impl Potential for Int64 with fn zero() {
  0L
}

///|
pub impl Potential for Int64 with fn add(a, b) {
  a + b
}

///|
pub impl Potential for Int64 with fn sub(a, b) {
  a - b
}

///|
pub impl Potential for Double with fn zero() {
  0.0
}

///|
pub impl Potential for Double with fn add(a, b) {
  a + b
}

///|
pub impl Potential for Double with fn sub(a, b) {
  a - b
}

///|
/// Weighted union-find maintaining potential differences `val[x] - val[y]`.
pub struct WeightedDisjointSet[W] {
  parents : Array[Int32]
  sizes : Array[Int32]
  weights : Array[W]
  mut sets : Int32
}

///|
pub fn[W] WeightedDisjointSet::new() -> WeightedDisjointSet[W] {
  { parents: [], sizes: [], weights: [], sets: 0, }
}

///|
pub fn[W : Potential] WeightedDisjointSet::with_size(
  n : Int32,
) -> WeightedDisjointSet[W] raise @spec.Refused {
  if n < 0 {
    raise @spec.Refused::Capacity(got=n)
  }
  let parents = Array::makei(n, i => i)
  let sizes = Array::make(n, 1)
  let weights = Array::makei(n, _ => W::zero())
  { parents, sizes, weights, sets: n, }
}

///|
pub fn[W : Potential] WeightedDisjointSet::add(
  self : WeightedDisjointSet[W],
) -> Int32 {
  let id = self.parents.length()
  self.parents.push(id)
  self.sizes.push(1)
  self.weights.push(W::zero())
  self.sets += 1
  id
}

///|
pub fn[W] WeightedDisjointSet::length(self : WeightedDisjointSet[W]) -> Int32 {
  self.parents.length()
}

///|
pub fn[W] WeightedDisjointSet::is_empty(self : WeightedDisjointSet[W]) -> Bool {
  self.parents.length() == 0
}

///|
pub fn[W] WeightedDisjointSet::set_count(
  self : WeightedDisjointSet[W],
) -> Int32 {
  self.sets
}

///|
pub fn[W] WeightedDisjointSet::clear(self : WeightedDisjointSet[W]) -> Unit {
  self.parents.clear()
  self.sizes.clear()
  self.weights.clear()
  self.sets = 0
}

///|
pub fn[W] WeightedDisjointSet::copy(
  self : WeightedDisjointSet[W],
) -> WeightedDisjointSet[W] {
  {
    parents: self.parents.copy(),
    sizes: self.sizes.copy(),
    weights: self.weights.copy(),
    sets: self.sets,
  }
}

///|
/// Returns `(root, val[x] - val[root])` with path compression.
pub fn[W : Potential] WeightedDisjointSet::find(
  self : WeightedDisjointSet[W],
  x : Int32,
) -> (Int32, W) {
  let p = self.parents[x]
  if p == x {
    return (x, W::zero())
  }
  let (root, pw) = self.find(p)
  self.parents[x] = root
  self.weights[x] = W::add(self.weights[x], pw)
  (root, self.weights[x])
}

///|
/// Asserts `val[x] - val[y] == delta`. Returns `false` if already connected with a conflicting potential.
pub fn[W : Potential] WeightedDisjointSet::union(
  self : WeightedDisjointSet[W],
  x : Int32,
  y : Int32,
  delta : W,
) -> Bool {
  let (rx, wx) = self.find(x)
  let (ry, wy) = self.find(y)
  if rx == ry {
    return W::sub(wx, wy) == delta
  }
  if self.sizes[rx] < self.sizes[ry] {
    self.parents[rx] = ry
    self.weights[rx] = W::sub(W::add(delta, wy), wx)
    self.sizes[ry] += self.sizes[rx]
  } else {
    self.parents[ry] = rx
    self.weights[ry] = W::sub(W::sub(wx, delta), wy)
    self.sizes[rx] += self.sizes[ry]
  }
  self.sets -= 1
  true
}

///|
pub fn[W : Potential] WeightedDisjointSet::connected(
  self : WeightedDisjointSet[W],
  x : Int32,
  y : Int32,
) -> Bool {
  self.find(x).0 == self.find(y).0
}

///|
/// Returns `Some(val[x] - val[y])` when `x` and `y` are in the same component.
pub fn[W : Potential] WeightedDisjointSet::diff(
  self : WeightedDisjointSet[W],
  x : Int32,
  y : Int32,
) -> W? {
  let (rx, wx) = self.find(x)
  let (ry, wy) = self.find(y)
  if rx == ry {
    Some(W::sub(wx, wy))
  } else {
    None
  }
}
