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
pub impl[T] @spec.Foldable for DaryHeap[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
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

///|
pub impl[T] @spec.Foldable for MinMaxHeap[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
/// Early-exit push traversal over `IndexHeap` live values.
pub fn[T] IndexHeap::step_fold(
  self : IndexHeap[T],
  visit : (T) -> Bool,
) -> Unit {
  for slot in self.heap {
    match self.values[slot] {
      Some(value) => if !visit(value) { return }
      None => ()
    }
  }
}

///|
/// Returns a `@spec.StepFold[T]` view of `IndexHeap`.
pub fn[T] IndexHeap::steps(self : IndexHeap[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub impl[T] @spec.Foldable for IndexHeap[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[T : @debug.Debug] @debug.Debug for IndexHeap[T] with fn to_repr(self) {
  let items : Array[@debug.Repr] = []
  self.step_fold(fn(v) {
    items.push(@debug.Debug::to_repr(v))
    true
  })
  @debug.Repr::ctor("IndexHeap", [(None, @debug.Repr::array(items))])
}

///|
pub extend IndexHeap with @debug.Debug::{to_repr}

///|
/// Early-exit push traversal over `PairingHeap` live values.
pub fn[T] PairingHeap::step_fold(
  self : PairingHeap[T],
  visit : (T) -> Bool,
) -> Unit {
  for value in self.values {
    match value {
      Some(v) => if !visit(v) { return }
      None => ()
    }
  }
}

///|
/// Returns a `@spec.StepFold[T]` view of `PairingHeap`.
pub fn[T] PairingHeap::steps(self : PairingHeap[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub impl[T] @spec.Foldable for PairingHeap[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[T : @debug.Debug] @debug.Debug for PairingHeap[T] with fn to_repr(self) {
  let items : Array[@debug.Repr] = []
  self.step_fold(fn(v) {
    items.push(@debug.Debug::to_repr(v))
    true
  })
  @debug.Repr::ctor("PairingHeap", [(None, @debug.Repr::array(items))])
}

///|
pub extend PairingHeap with @debug.Debug::{to_repr}

///|
/// Early-exit push traversal over `FibonacciHeap` live values.
pub fn[T] FibonacciHeap::step_fold(
  self : FibonacciHeap[T],
  visit : (T) -> Bool,
) -> Unit {
  for value in self.values {
    match value {
      Some(v) => if !visit(v) { return }
      None => ()
    }
  }
}

///|
/// Returns a `@spec.StepFold[T]` view of `FibonacciHeap`.
pub fn[T] FibonacciHeap::steps(self : FibonacciHeap[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub impl[T] @spec.Foldable for FibonacciHeap[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[T : @debug.Debug] @debug.Debug for FibonacciHeap[T] with fn to_repr(
  self,
) {
  let items : Array[@debug.Repr] = []
  self.step_fold(fn(v) {
    items.push(@debug.Debug::to_repr(v))
    true
  })
  @debug.Repr::ctor("FibonacciHeap", [(None, @debug.Repr::array(items))])
}

///|
pub extend FibonacciHeap with @debug.Debug::{to_repr}
