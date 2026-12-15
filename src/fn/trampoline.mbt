///|
/// Stack-safe tail-recursive / mutually-recursive computation trampoline.
/// Runs arbitrarily deep recursion in O(1) call stack across all targets
/// (`wasm`, `wasm-gc`, `js`, `native`).
pub enum Trampoline[T] {
  Done(T)
  More(() -> Trampoline[T])
}

///|
/// Lifts a finished value into `Trampoline[T]`.
pub fn[T] Trampoline::done(value : T) -> Trampoline[T] {
  Done(value)
}

///|
/// Defers a recursive step without growing the call stack.
pub fn[T] Trampoline::defer_(thunk : () -> Trampoline[T]) -> Trampoline[T] {
  More(thunk)
}

///|
/// Transforms the final value of a `Trampoline[T]`.
pub fn[A, B] Trampoline::map(
  self : Trampoline[A],
  f : (A) -> B,
) -> Trampoline[B] {
  self.and_then(fn(a) { Done(f(a)) })
}

///|
/// Sequences a continuation onto `self` without growing the call stack.
pub fn[A, B] Trampoline::and_then(
  self : Trampoline[A],
  f : (A) -> Trampoline[B],
) -> Trampoline[B] {
  match self {
    Done(a) => More(fn() { f(a) })
    More(step) => More(fn() { step().and_then(f) })
  }
}

///|
/// Executes the trampoline iteratively in O(1) call stack until `Done(v)`.
pub fn[T] Trampoline::run(self : Trampoline[T]) -> T {
  let mut cur = self
  while true {
    match cur {
      Done(v) => return v
      More(thunk) => cur = thunk()
    }
  }
  abort("unreachable")
}
