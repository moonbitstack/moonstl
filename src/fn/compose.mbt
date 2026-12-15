///|
/// Identity function returning its argument unchanged.
pub fn[T] identity(x : T) -> T {
  x
}

///|
/// Returns a closure that ignores its argument and always returns `x`.
pub fn[A, B] constant(x : A) -> (B) -> A {
  fn(_) { x }
}

///|
/// Swaps the two arguments of a binary function.
pub fn[A, B, C] flip(f : (A, B) -> C) -> (B, A) -> C {
  fn(b, a) { f(a, b) }
}

///|
/// Fixes the first argument of a binary function.
pub fn[A, B, C] partial1(f : (A, B) -> C, a : A) -> (B) -> C {
  fn(b) { f(a, b) }
}

///|
/// Fixes the first two arguments of a ternary function.
pub fn[A, B, C, D] partial2(f : (A, B, C) -> D, a : A, b : B) -> (C) -> D {
  fn(c) { f(a, b, c) }
}

///|
/// Curries a tuple-taking function `(A, B) -> C` into `(A) -> (B) -> C`.
pub fn[A, B, C] curry(f : (A, B) -> C) -> (A) -> (B) -> C {
  fn(a) { fn(b) { f(a, b) } }
}

///|
/// Uncurries `(A) -> (B) -> C` into `(A, B) -> C`.
pub fn[A, B, C] uncurry(f : (A) -> (B) -> C) -> (A, B) -> C {
  fn(a, b) { f(a)(b) }
}

///|
/// Mathematical function composition `(f ∘ g)(x) = f(g(x))`.
pub fn[A, B, C] compose(f : (B) -> C, g : (A) -> B) -> (A) -> C {
  fn(a) { f(g(a)) }
}

///|
/// Left-to-right 2-stage pipeline `g(f(x))`.
pub fn[A, B, C] pipe2(f : (A) -> B, g : (B) -> C) -> (A) -> C {
  fn(a) { g(f(a)) }
}

///|
/// Left-to-right 3-stage pipeline `h(g(f(x)))`.
pub fn[A, B, C, D] pipe3(f : (A) -> B, g : (B) -> C, h : (C) -> D) -> (A) -> D {
  fn(a) { h(g(f(a))) }
}
