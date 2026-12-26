///|
/// Early-exit push traversal over `IndexMap`.
pub fn[K, V] IndexMap::step_fold(
  self : IndexMap[K, V],
  visit : ((K, V)) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[(K, V)]` view of `IndexMap`.
pub fn[K, V] IndexMap::steps(self : IndexMap[K, V]) -> @spec.StepFold[(K, V)] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `IndexSet`.
pub fn[K] IndexSet::step_fold(self : IndexSet[K], visit : (K) -> Bool) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[K]` view of `IndexSet`.
pub fn[K] IndexSet::steps(self : IndexSet[K]) -> @spec.StepFold[K] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `FlatMap`.
pub fn[K, V] FlatMap::step_fold(
  self : FlatMap[K, V],
  visit : ((K, V)) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[(K, V)]` view of `FlatMap`.
pub fn[K, V] FlatMap::steps(self : FlatMap[K, V]) -> @spec.StepFold[(K, V)] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `FlatSet`.
pub fn[K] FlatSet::step_fold(self : FlatSet[K], visit : (K) -> Bool) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[K]` view of `FlatSet`.
pub fn[K] FlatSet::steps(self : FlatSet[K]) -> @spec.StepFold[K] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `Counter`.
pub fn[K] Counter::step_fold(
  self : Counter[K],
  visit : ((K, Int32)) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[(K, Int32)]` view of `Counter`.
pub fn[K] Counter::steps(self : Counter[K]) -> @spec.StepFold[(K, Int32)] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `BiMap`.
pub fn[K, V] BiMap::step_fold(
  self : BiMap[K, V],
  visit : ((K, V)) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[(K, V)]` view of `BiMap`.
pub fn[K, V] BiMap::steps(self : BiMap[K, V]) -> @spec.StepFold[(K, V)] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub impl[K, V] @spec.Foldable for IndexMap[K, V] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[K] @spec.Foldable for IndexSet[K] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[K, V] @spec.Foldable for FlatMap[K, V] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[K] @spec.Foldable for FlatSet[K] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[K] @spec.Foldable for Counter[K] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[K, V] @spec.Foldable for BiMap[K, V] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}
