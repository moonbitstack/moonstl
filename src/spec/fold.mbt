///|
/// Control signal for single-pass early-exit folding.
/// `Continue(state)` keeps reading from the source; `Stop(state)` halts
/// traversal immediately without pulling any further elements.
#derive(Eq, Debug)
pub(all) enum StepResult[S] {
  Continue(S)
  Stop(S)
}

///|
pub extend StepResult with Eq::{equal, not_equal}

///|
pub extend StepResult with Debug::{to_repr}

///|
/// Extracts the state carried by `Continue` or `Stop`.
pub fn[S] StepResult::value(self : StepResult[S]) -> S {
  match self {
    Continue(s) => s
    Stop(s) => s
  }
}

///|
/// Whether the step requested early termination.
pub fn[S] StepResult::is_stopped(self : StepResult[S]) -> Bool {
  self is Stop(_)
}

///|
/// Open horizontal protocol for containers and lazy sequences that support
/// single-pass early-exit push traversal. Typed element traversal flows through
/// `StepFold[T]` (returned by each container's `.steps()`), while `Foldable`
/// standardizes element-agnostic traversal, counting, and emptiness checks.
pub(open) trait Foldable {
  fn step_drive(Self, () -> Bool) -> Unit
  fn step_count(Self) -> Int32 = _
  fn step_is_empty(Self) -> Bool = _
}

///|
impl Foldable with fn step_count(self) {
  let mut count = 0
  self.step_drive(fn() {
    count = count + 1
    true
  })
  count
}

///|
impl Foldable with fn step_is_empty(self) {
  let mut empty = true
  self.step_drive(fn() {
    empty = false
    false
  })
  empty
}

///|
/// Horizontal push-traversal protocol shared across containers, lazy sequences,
/// and transducers. Returning `false` from the visitor callback halts the
/// traversal immediately.
struct StepFold[T] {
  run : ((T) -> Bool) -> Unit
}

///|
/// Constructs a `StepFold[T]` from a push-traversal function.
pub fn[T] StepFold::make(run : ((T) -> Bool) -> Unit) -> StepFold[T] {
  { run, }
}

///|
/// Drives `self` with `visit`, halting as soon as `visit` returns `false`.
pub fn[T] StepFold::step_fold(self : StepFold[T], visit : (T) -> Bool) -> Unit {
  (self.run)(visit)
}

///|
/// Adapts an `Array[T]` to `StepFold[T]`.
pub fn[T] StepFold::from_array(arr : Array[T]) -> StepFold[T] {
  {
    run: fn(visit) {
      for x in arr {
        if !visit(x) {
          return
        }
      }
    },
  }
}

///|
/// Adapts an `ArrayView[T]` to `StepFold[T]`.
pub fn[T] StepFold::from_view(view : ArrayView[T]) -> StepFold[T] {
  {
    run: fn(visit) {
      for x in view {
        if !visit(x) {
          return
        }
      }
    },
  }
}

///|
/// Adapts an `Iter[T]` to `StepFold[T]`.
pub fn[T] StepFold::from_iter(it : Iter[T]) -> StepFold[T] {
  {
    run: fn(visit) {
      while true {
        match it.next() {
          Some(x) => if !visit(x) { return }
          None => return
        }
      }
    },
  }
}

///|
/// Counts the elements yielded by `self` in one pass.
pub fn[T] StepFold::count(self : StepFold[T]) -> Int32 {
  let mut n = 0
  self.step_fold(fn(_) {
    n = n + 1
    true
  })
  n
}

///|
/// Returns `true` if any element satisfies `pred`, stopping on the first match.
pub fn[T] StepFold::any(self : StepFold[T], pred : (T) -> Bool) -> Bool {
  let mut found = false
  self.step_fold(fn(x) {
    if pred(x) {
      found = true
      false
    } else {
      true
    }
  })
  found
}

///|
/// Returns `true` if every element satisfies `pred`, stopping on the first mismatch.
pub fn[T] StepFold::all(self : StepFold[T], pred : (T) -> Bool) -> Bool {
  let mut ok = true
  self.step_fold(fn(x) {
    if !pred(x) {
      ok = false
      false
    } else {
      true
    }
  })
  ok
}

///|
/// Returns the first element satisfying `pred`, or `None`.
pub fn[T] StepFold::find(self : StepFold[T], pred : (T) -> Bool) -> T? {
  let mut found : T? = None
  self.step_fold(fn(x) {
    if pred(x) {
      found = Some(x)
      false
    } else {
      true
    }
  })
  found
}

///|
pub impl[T] Foldable for StepFold[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[T] Foldable for Array[T] with fn step_drive(self, visit) {
  for _ in self {
    if !visit() {
      return
    }
  }
}

///|
pub impl[T] Foldable for ArrayView[T] with fn step_drive(self, visit) {
  for _ in self {
    if !visit() {
      return
    }
  }
}

///|
pub impl[T] Foldable for Iter[T] with fn step_drive(self, visit) {
  while true {
    match self.next() {
      Some(_) => if !visit() { return }
      None => return
    }
  }
}

///|
/// Folds `src` from `init` using `f`, stopping as soon as `f` returns
/// `StepResult::Stop`.
pub fn[T, S] fold_steps(
  src : StepFold[T],
  init~ : S,
  f : (S, T) -> StepResult[S],
) -> S {
  let mut acc = init
  src.step_fold(fn(x) {
    match f(acc, x) {
      Continue(next) => {
        acc = next
        true
      }
      Stop(final_acc) => {
        acc = final_acc
        false
      }
    }
  })
  acc
}
