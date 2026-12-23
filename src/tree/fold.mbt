///|
/// Early-exit push traversal over `SkipList`.
pub fn[T] SkipList::step_fold(self : SkipList[T], visit : (T) -> Bool) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view of `SkipList`.
pub fn[T] SkipList::steps(self : SkipList[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `Treap`.
pub fn[K, V] Treap::step_fold(
  self : Treap[K, V],
  visit : ((K, V)) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[(K, V)]` view of `Treap`.
pub fn[K, V] Treap::steps(self : Treap[K, V]) -> @spec.StepFold[(K, V)] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `OrderStatisticTree`.
pub fn[T] OrderStatisticTree::step_fold(
  self : OrderStatisticTree[T],
  visit : (T) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view of `OrderStatisticTree`.
pub fn[T] OrderStatisticTree::steps(
  self : OrderStatisticTree[T],
) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `ArenaTree` live node values.
pub fn[T] ArenaTree::step_fold(
  self : ArenaTree[T],
  visit : (T) -> Bool,
) -> Unit {
  for slot in self.values {
    match slot {
      Some(v) => if !visit(v) { return }
      None => ()
    }
  }
}

///|
/// Returns a `@spec.StepFold[T]` view of `ArenaTree` live node values.
pub fn[T] ArenaTree::steps(self : ArenaTree[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}
