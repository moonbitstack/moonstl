// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Composable typed property descriptor (`__get__` / `__set__` without runtime reflection).
pub struct Lens[S, A] {
  priv getter : (S) -> A
  priv setter : (S, A) -> S
}

///|
pub fn[S, A] Lens::new(get~ : (S) -> A, set~ : (S, A) -> S) -> Lens[S, A] {
  { getter: get, setter: set, }
}

///|
pub fn[S, A] Lens::get(self : Lens[S, A], target : S) -> A {
  (self.getter)(target)
}

///|
pub fn[S, A] Lens::set(self : Lens[S, A], target : S, value : A) -> S {
  (self.setter)(target, value)
}

///|
pub fn[S, A] Lens::modify(self : Lens[S, A], target : S, f : (A) -> A) -> S {
  (self.setter)(target, f((self.getter)(target)))
}

///|
pub fn[S, A, B] Lens::compose(
  self : Lens[S, A],
  inner : Lens[A, B],
) -> Lens[S, B] {
  {
    getter: fn(s) { inner.get(self.get(s)) },
    setter: fn(s, b) { self.set(s, inner.set(self.get(s), b)) },
  }
}

///|
/// Composable partial property descriptor for optional fields (`__get__` / `__set__`).
pub struct OptionalLens[S, A] {
  priv getter : (S) -> A?
  priv setter : (S, A) -> S
}

///|
pub fn[S, A] OptionalLens::new(
  get~ : (S) -> A?,
  set~ : (S, A) -> S,
) -> OptionalLens[S, A] {
  { getter: get, setter: set, }
}

///|
pub fn[S, A] OptionalLens::from_lens(lens : Lens[S, A]) -> OptionalLens[S, A] {
  { getter: fn(s) { Some(lens.get(s)) }, setter: lens.setter, }
}

///|
pub fn[S, A] OptionalLens::get(self : OptionalLens[S, A], target : S) -> A? {
  (self.getter)(target)
}

///|
pub fn[S, A] OptionalLens::set(
  self : OptionalLens[S, A],
  target : S,
  value : A,
) -> S {
  (self.setter)(target, value)
}

///|
pub fn[S, A] OptionalLens::modify(
  self : OptionalLens[S, A],
  target : S,
  f : (A) -> A,
) -> S {
  match (self.getter)(target) {
    Some(v) => (self.setter)(target, f(v))
    None => target
  }
}

///|
pub fn[S, A, B] OptionalLens::compose(
  self : OptionalLens[S, A],
  inner : OptionalLens[A, B],
) -> OptionalLens[S, B] {
  {
    getter: fn(s) {
      match self.get(s) {
        Some(a) => inner.get(a)
        None => None
      }
    },
    setter: fn(s, b) {
      match self.get(s) {
        Some(a) => self.set(s, inner.set(a, b))
        None => s
      }
    },
  }
}
