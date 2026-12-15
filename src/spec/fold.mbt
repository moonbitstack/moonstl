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
/// Horizontal push-traversal protocol shared across containers, lazy sequences,
/// and transducers. Returning `false` from the visitor callback halts the
/// traversal immediately.
pub struct StepFold[T] {
  priv run : ((T) -> Bool) -> Unit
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

///|
/// Associative binary operation with an identity element (`empty`), used for
/// sequential and parallel reduction.
pub(open) trait Monoid {
  fn empty() -> Self
  fn combine(Self, Self) -> Self
}

///|
pub impl Monoid for Int32 with fn empty() {
  0
}

///|
pub impl Monoid for Int32 with fn combine(a, b) {
  a + b
}

///|
pub impl Monoid for Int64 with fn empty() {
  0L
}

///|
pub impl Monoid for Int64 with fn combine(a, b) {
  a + b
}

///|
pub impl Monoid for Double with fn empty() {
  0.0
}

///|
pub impl Monoid for Double with fn combine(a, b) {
  a + b
}

///|
pub impl Monoid for String with fn empty() {
  ""
}

///|
pub impl Monoid for String with fn combine(a, b) {
  a + b
}

///|
pub impl[T] Monoid for Array[T] with fn empty() {
  []
}

///|
pub impl[T] Monoid for Array[T] with fn combine(a, b) {
  let out : Array[T] = Array(capacity=a.length() + b.length())
  for x in a {
    out.push(x)
  }
  for x in b {
    out.push(x)
  }
  out
}

///|
/// Reusable reduction recipe with an explicit accumulator initializer,
/// early-exit step function, and finalizer.
pub struct Reducer[Acc, T] {
  init : () -> Acc
  step : (Acc, T) -> StepResult[Acc]
  finish : (Acc) -> Acc
}

///|
/// Constructs a `Reducer` from `init`, `step`, and an optional `finish`
/// transform (defaulting to identity).
pub fn[Acc, T] Reducer::new(
  init~ : () -> Acc,
  step~ : (Acc, T) -> StepResult[Acc],
  finish~ : (Acc) -> Acc = fn(a) { a },
) -> Reducer[Acc, T] {
  { init, step, finish, }
}

///|
/// Builds a `Reducer` from any `Monoid`.
pub fn[M : Monoid] Reducer::from_monoid() -> Reducer[M, M] {
  {
    init: fn() { M::empty() },
    step: fn(acc, x) { Continue(M::combine(acc, x)) },
    finish: fn(acc) { acc },
  }
}

///|
/// Single-pass, zero-intermediate-allocation composable stream transformation.
/// Stateful stages allocate fresh state per `transduce` execution, so a single
/// `Transducer` value can be reused safely across multiple runs.
pub struct Transducer[A, B] {
  priv run : ((B) -> Bool) -> (A) -> Bool
}

///|
/// Passes elements through unchanged.
pub fn[T] Transducer::identity() -> Transducer[T, T] {
  { run: fn(down) { down }, }
}

///|
/// Transforms each element with `f`.
pub fn[A, B] Transducer::mapping(f : (A) -> B) -> Transducer[A, B] {
  { run: fn(down) { fn(a) { down(f(a)) } }, }
}

///|
/// Keeps only elements satisfying `pred`.
pub fn[T] Transducer::filtering(pred : (T) -> Bool) -> Transducer[T, T] {
  { run: fn(down) { fn(x) { if pred(x) { down(x) } else { true } } }, }
}

///|
/// Maps and filters in one pass, forwarding `Some(b)` and skipping `None`.
pub fn[A, B] Transducer::filter_map(f : (A) -> B?) -> Transducer[A, B] {
  {
    run: fn(down) {
      fn(a) {
        match f(a) {
          Some(b) => down(b)
          None => true
        }
      }
    },
  }
}

///|
/// Forwards at most `n` elements, then stops upstream traversal.
pub fn[T] Transducer::taking(n : Int32) -> Transducer[T, T] {
  {
    run: fn(down) {
      let mut rem = n
      fn(x) {
        if rem <= 0 {
          return false
        }
        rem = rem - 1
        let cont = down(x)
        cont && rem > 0
      }
    },
  }
}

///|
/// Skips the first `n` elements and forwards the rest.
pub fn[T] Transducer::dropping(n : Int32) -> Transducer[T, T] {
  {
    run: fn(down) {
      let mut rem = n
      fn(x) {
        if rem > 0 {
          rem = rem - 1
          true
        } else {
          down(x)
        }
      }
    },
  }
}

///|
/// Forwards elements while `pred` holds, then stops upstream traversal.
pub fn[T] Transducer::take_while(pred : (T) -> Bool) -> Transducer[T, T] {
  {
    run: fn(down) {
      let mut active = true
      fn(x) {
        if !active {
          return false
        }
        if pred(x) {
          down(x)
        } else {
          active = false
          false
        }
      }
    },
  }
}

///|
/// Skips elements while `pred` holds, then forwards all remaining elements.
pub fn[T] Transducer::drop_while(pred : (T) -> Bool) -> Transducer[T, T] {
  {
    run: fn(down) {
      let mut dropping = true
      fn(x) {
        if dropping {
          if pred(x) {
            true
          } else {
            dropping = false
            down(x)
          }
        } else {
          down(x)
        }
      }
    },
  }
}

///|
/// Drops consecutive elements for which `eq(prev, cur)` is `true`.
pub fn[T] Transducer::dedup_by(eq : (T, T) -> Bool) -> Transducer[T, T] {
  {
    run: fn(down) {
      let mut prev : T? = None
      fn(x) {
        match prev {
          Some(p) if eq(p, x) => true
          _ => {
            prev = Some(x)
            down(x)
          }
        }
      }
    },
  }
}

///|
/// Maps each element to a `StepFold` source and flattens its elements
/// downstream, propagating early termination.
pub fn[A, B] Transducer::flat_mapping(
  f : (A) -> StepFold[B],
) -> Transducer[A, B] {
  {
    run: fn(down) {
      fn(a) {
        let mut keep_going = true
        f(a).step_fold(fn(b) {
          let cont = down(b)
          if !cont {
            keep_going = false
          }
          cont
        })
        keep_going
      }
    },
  }
}

///|
/// Observes each element with `f` without modifying it.
pub fn[T] Transducer::inspect(f : (T) -> Unit) -> Transducer[T, T] {
  {
    run: fn(down) {
      fn(x) {
        f(x)
        down(x)
      }
    },
  }
}

///|
/// Composes `self` followed by `next` in data-flow order (`self |> next`).
pub fn[A, M, B] Transducer::and_then(
  self : Transducer[A, M],
  next : Transducer[M, B],
) -> Transducer[A, B] {
  { run: fn(down) { (self.run)((next.run)(down)) }, }
}

///|
/// Applies `xf` to `src` and folds the surviving outputs with `reducer`.
pub fn[A, B, Acc] transduce(
  src : StepFold[A],
  xf : Transducer[A, B],
  reducer : Reducer[Acc, B],
) -> Acc {
  let mut acc = (reducer.init)()
  let step = (xf.run)(fn(b) {
    match (reducer.step)(acc, b) {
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
  src.step_fold(step)
  (reducer.finish)(acc)
}

///|
/// Applies `xf` to an `Iter[A]` and folds the surviving outputs with `reducer`.
pub fn[A, B, Acc] transduce_iter(
  src : Iter[A],
  xf : Transducer[A, B],
  reducer : Reducer[Acc, B],
) -> Acc {
  transduce(StepFold::from_iter(src), xf, reducer)
}

///|
/// Collects the result of applying `xf` to `src` into an `Array[B]`.
pub fn[A, B] transduce_array(
  src : StepFold[A],
  xf : Transducer[A, B],
) -> Array[B] {
  let out : Array[B] = []
  let step = (xf.run)(fn(b) {
    out.push(b)
    true
  })
  src.step_fold(step)
  out
}

///|
/// Collects the result of applying `xf` to `src : Iter[A]` into an `Array[B]`.
pub fn[A, B] transduce_iter_array(
  src : Iter[A],
  xf : Transducer[A, B],
) -> Array[B] {
  transduce_array(StepFold::from_iter(src), xf)
}

///|
/// Reduces `src` using a `Monoid`.
pub fn[M : Monoid] reduce_with(src : StepFold[M]) -> M {
  transduce(src, Transducer::identity(), Reducer::from_monoid())
}
