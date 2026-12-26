///|
pub using @spec {
  type StepResult,
  type StepFold,
  trait Foldable,
  trait Monoid,
  type Reducer,
  type Transducer,
  fold_steps,
  transduce,
  transduce_iter,
  transduce_array,
  transduce_iter_array,
  reduce_with,
}

///|
/// Ergonomic alias for `@spec.Transducer::partitioning`.
pub fn[T] partitioning(
  size : Int32,
  include_partial~ : Bool = true,
) -> @spec.Transducer[T, Array[T]] {
  @spec.Transducer::partitioning(size, include_partial~)
}

///|
/// Ergonomic alias for `@spec.Transducer::windowing`.
pub fn[T] windowing(size : Int32) -> @spec.Transducer[T, Array[T]] {
  @spec.Transducer::windowing(size)
}

///|
/// Ergonomic alias for `@spec.Transducer::enumerating`.
pub fn[T] enumerating(start~ : Int32 = 0) -> @spec.Transducer[T, (Int32, T)] {
  @spec.Transducer::enumerating(start~)
}

///|
/// Ergonomic alias for `@spec.Transducer::interposing`.
pub fn[T] interposing(sep : T) -> @spec.Transducer[T, T] {
  @spec.Transducer::interposing(sep)
}

///|
/// Ergonomic alias for `@spec.Transducer::mapping`.
pub fn[A, B] mapping(f : (A) -> B) -> @spec.Transducer[A, B] {
  @spec.Transducer::mapping(f)
}

///|
/// Ergonomic alias for `@spec.Transducer::filtering`.
pub fn[T] filtering(pred : (T) -> Bool) -> @spec.Transducer[T, T] {
  @spec.Transducer::filtering(pred)
}

///|
/// Ergonomic alias for `@spec.Transducer::filter_map`.
pub fn[A, B] filter_map(f : (A) -> B?) -> @spec.Transducer[A, B] {
  @spec.Transducer::filter_map(f)
}

///|
/// Ergonomic alias for `@spec.Transducer::taking`.
pub fn[T] taking(n : Int32) -> @spec.Transducer[T, T] {
  @spec.Transducer::taking(n)
}

///|
/// Ergonomic alias for `@spec.Transducer::dropping`.
pub fn[T] dropping(n : Int32) -> @spec.Transducer[T, T] {
  @spec.Transducer::dropping(n)
}

///|
/// Ergonomic alias for `@spec.Transducer::take_while`.
pub fn[T] take_while(pred : (T) -> Bool) -> @spec.Transducer[T, T] {
  @spec.Transducer::take_while(pred)
}

///|
/// Ergonomic alias for `@spec.Transducer::drop_while`.
pub fn[T] drop_while(pred : (T) -> Bool) -> @spec.Transducer[T, T] {
  @spec.Transducer::drop_while(pred)
}

///|
/// Ergonomic alias for `@spec.Transducer::dedup_by`.
pub fn[T] dedup_by(eq : (T, T) -> Bool) -> @spec.Transducer[T, T] {
  @spec.Transducer::dedup_by(eq)
}

///|
/// Ergonomic alias for `@spec.Transducer::flat_mapping`.
pub fn[A, B] flat_mapping(
  f : (A) -> @spec.StepFold[B],
) -> @spec.Transducer[A, B] {
  @spec.Transducer::flat_mapping(f)
}

///|
/// Composes two transducers in data-flow order (`first |> second`).
pub fn[A, M, B] compose_xf(
  first : @spec.Transducer[A, M],
  second : @spec.Transducer[M, B],
) -> @spec.Transducer[A, B] {
  first.and_then(second)
}
