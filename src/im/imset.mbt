///|
/// Persistent structural-sharing hash set backed by `ImMap[K, Unit]`.
struct ImSet[K] {
  inner : ImMap[K, Unit]
}

///|
/// An empty persistent set.
pub fn[K] ImSet::new(hash_seed~ : Int32 = @spec.hash_seed()) -> ImSet[K] {
  { inner: ImMap::new(hash_seed~), }
}

///|
/// Builds a persistent set from an array view.
pub fn[K : Hash + Eq] ImSet::from_array(
  values : ArrayView[K],
  hash_seed~ : Int32 = @spec.hash_seed(),
) -> ImSet[K] {
  let mut s : ImSet[K] = ImSet::new(hash_seed~)
  for v in values {
    s = s.insert(v)
  }
  s
}

///|
/// Builds a persistent set from an iterator.
pub fn[K : Hash + Eq] ImSet::from_iter(
  values : Iter[K],
  hash_seed~ : Int32 = @spec.hash_seed(),
) -> ImSet[K] {
  let mut s : ImSet[K] = ImSet::new(hash_seed~)
  for v in values {
    s = s.insert(v)
  }
  s
}

///|
/// Whether `key` is present.
pub fn[K : Hash + Eq] ImSet::contains(self : ImSet[K], key : K) -> Bool {
  self.inner.contains(key)
}

///|
/// Returns a new set including `key`, leaving `self` unchanged.
pub fn[K : Hash + Eq] ImSet::insert(self : ImSet[K], key : K) -> ImSet[K] {
  { inner: self.inner.set(key, ()), }
}

///|
/// Returns a new set excluding `key`, leaving `self` unchanged.
pub fn[K : Hash + Eq] ImSet::remove(self : ImSet[K], key : K) -> ImSet[K] {
  { inner: self.inner.remove(key), }
}

///|
/// Number of elements in the set.
pub fn[K] ImSet::length(self : ImSet[K]) -> Int32 {
  self.inner.length()
}

///|
/// Whether the set is empty.
pub fn[K] ImSet::is_empty(self : ImSet[K]) -> Bool {
  self.inner.is_empty()
}

///|
/// Returns elements present in either set.
pub fn[K : Hash + Eq] ImSet::union(
  self : ImSet[K],
  other : ImSet[K],
) -> ImSet[K] {
  { inner: self.inner.union(other.inner), }
}

///|
/// Returns elements present in both sets.
pub fn[K : Hash + Eq] ImSet::intersection(
  self : ImSet[K],
  other : ImSet[K],
) -> ImSet[K] {
  { inner: self.inner.intersection(other.inner), }
}

///|
/// Returns elements present in `self` but not `other`.
pub fn[K : Hash + Eq] ImSet::difference(
  self : ImSet[K],
  other : ImSet[K],
) -> ImSet[K] {
  { inner: self.inner.difference(other.inner), }
}

///|
/// Whether every element in `self` is also in `other`.
pub fn[K : Hash + Eq] ImSet::is_subset(
  self : ImSet[K],
  other : ImSet[K],
) -> Bool {
  if self.length() > other.length() {
    return false
  }
  let mut ok = true
  self.step_fold(fn(k) {
    if !other.contains(k) {
      ok = false
      false
    } else {
      true
    }
  })
  ok
}

///|
/// Collects all elements into an array.
pub fn[K] ImSet::to_array(self : ImSet[K]) -> Array[K] {
  let out : Array[K] = Array(capacity=self.length())
  self.step_fold(fn(k) {
    out.push(k)
    true
  })
  out
}

///|
/// Iterates elements.
pub fn[K] ImSet::iter(self : ImSet[K]) -> Iter[K] {
  self.to_array().iter()
}

///|
/// Early-exit push traversal over elements.
pub fn[K] ImSet::step_fold(self : ImSet[K], visit : (K) -> Bool) -> Unit {
  self.inner.step_fold(fn(p) { visit(p.0) })
}

///|
/// Returns a `@spec.StepFold[K]` view.
pub fn[K] ImSet::steps(self : ImSet[K]) -> @spec.StepFold[K] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub impl[K] @spec.Foldable for ImSet[K] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[K : Hash + Eq] Eq for ImSet[K] with fn equal(self, other) {
  self.inner == other.inner
}

///|
pub extend ImSet with Eq::{equal, not_equal}

///|
pub impl[K] Default for ImSet[K] with fn default() {
  ImSet::new()
}

///|
pub extend ImSet with Default::{default}
