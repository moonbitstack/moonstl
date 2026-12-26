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
/// Applies `xf` to `src` and folds the surviving outputs with `reducer`.
pub fn[A, B, Acc] transduce(
  src : StepFold[A],
  xf : Transducer[A, B],
  reducer : Reducer[Acc, B],
) -> Acc {
  let mut acc = (reducer.init)()
  let stepper = (xf.run)({
    step: fn(b) {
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
    },
    flush: fn() { () },
  })
  src.step_fold(stepper.step)
  (stepper.flush)()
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
  let stepper = (xf.run)({
    step: fn(b) {
      out.push(b)
      true
    },
    flush: fn() { () },
  })
  src.step_fold(stepper.step)
  (stepper.flush)()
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

///|
/// Fluent method form of `transduce` on `StepFold`.
pub fn[A, B, Acc] StepFold::transduce(
  self : StepFold[A],
  xf : Transducer[A, B],
  reducer : Reducer[Acc, B],
) -> Acc {
  transduce(self, xf, reducer)
}

///|
/// Fluent method form of `transduce_array` on `StepFold`.
pub fn[A, B] StepFold::transduce_array(
  self : StepFold[A],
  xf : Transducer[A, B],
) -> Array[B] {
  transduce_array(self, xf)
}

///|
/// Fluent method form of `reduce_with` on `StepFold`.
pub fn[M : Monoid] StepFold::reduce(self : StepFold[M]) -> M {
  reduce_with(self)
}
