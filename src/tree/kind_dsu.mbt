///|
/// Extended-domain disjoint set supporting `k` cyclic relation classes (default `k = 2` for same/opposite).
pub struct KindDisjointSet {
  n : Int32
  k : Int32
  dsu : DisjointSet
}

///|
pub fn KindDisjointSet::new(
  n : Int32,
  kinds~ : Int32 = 2,
) -> KindDisjointSet raise @spec.Refused {
  if n < 0 {
    raise @spec.Refused::Capacity(got=n)
  }
  if kinds < 2 {
    raise @spec.Refused::Arity(got=kinds)
  }
  let dsu = DisjointSet::new()
  let total = n * kinds
  for _ in 0..<total {
    ignore(dsu.add())
  }
  { n, k: kinds, dsu, }
}

///|
pub fn KindDisjointSet::length(self : KindDisjointSet) -> Int32 {
  self.n
}

///|
pub fn KindDisjointSet::kinds(self : KindDisjointSet) -> Int32 {
  self.k
}

///|
fn KindDisjointSet::slot(
  self : KindDisjointSet,
  x : Int32,
  domain : Int32,
) -> Int32 {
  x * self.k + domain
}

///|
/// Asserts `kind(x) - kind(y) ≡ relation (mod k)`. Returns `false` on contradiction.
pub fn KindDisjointSet::union(
  self : KindDisjointSet,
  x : Int32,
  y : Int32,
  relation : Int32,
) -> Bool {
  let rel = (relation % self.k + self.k) % self.k
  for d in 0..<self.k {
    let target = (d + rel) % self.k
    if d != 0 && self.dsu.connected(self.slot(x, 0), self.slot(y, target)) {
      return false
    }
  }
  // Check consistency against all shifted pairs before mutating.
  for d in 0..<self.k {
    if d != rel && self.dsu.connected(self.slot(x, 0), self.slot(y, d)) {
      return false
    }
  }
  for d in 0..<self.k {
    ignore(self.dsu.union(self.slot(x, d), self.slot(y, (d + rel) % self.k)))
  }
  true
}

///|
/// Returns `Some(r)` where `kind(x) - kind(y) ≡ r (mod k)`, or `None` if unrelated.
pub fn KindDisjointSet::relate(
  self : KindDisjointSet,
  x : Int32,
  y : Int32,
) -> Int32? {
  for d in 0..<self.k {
    if self.dsu.connected(self.slot(x, 0), self.slot(y, d)) {
      return Some(d)
    }
  }
  None
}

///|
pub fn KindDisjointSet::union_same(
  self : KindDisjointSet,
  x : Int32,
  y : Int32,
) -> Bool {
  self.union(x, y, 0)
}

///|
pub fn KindDisjointSet::union_opposite(
  self : KindDisjointSet,
  x : Int32,
  y : Int32,
) -> Bool {
  self.union(x, y, 1)
}

///|
pub fn KindDisjointSet::are_same(
  self : KindDisjointSet,
  x : Int32,
  y : Int32,
) -> Bool {
  self.dsu.connected(self.slot(x, 0), self.slot(y, 0))
}

///|
pub fn KindDisjointSet::are_opposite(
  self : KindDisjointSet,
  x : Int32,
  y : Int32,
) -> Bool {
  self.dsu.connected(self.slot(x, 0), self.slot(y, 1))
}
