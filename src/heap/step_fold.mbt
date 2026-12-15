///|
/// Early-exit push traversal over `DaryHeap`.
pub fn[T] DaryHeap::step_fold(self : DaryHeap[T], visit : (T) -> Bool) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view of `DaryHeap`.
pub fn[T] DaryHeap::steps(self : DaryHeap[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `MinMaxHeap`.
pub fn[T] MinMaxHeap::step_fold(
  self : MinMaxHeap[T],
  visit : (T) -> Bool,
) -> Unit {
  for item in self.items {
    if !visit(item) {
      return
    }
  }
}

///|
/// Returns a `@spec.StepFold[T]` view of `MinMaxHeap`.
pub fn[T] MinMaxHeap::steps(self : MinMaxHeap[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}
