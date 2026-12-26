///|
/// Persistent structural-sharing vector backed by a 32-way Relaxed Radix
/// Balanced Tree (RRB-Vector). Supports O(log32 N) random access, update,
/// push/pop, and O(log N) persistent `concat` and `slice` without copying
/// untouched subtrees.
struct ImVec[T] {
  root : RrbNode[T]?
  len : Int32
  shift : Int32
}

///|
/// An empty persistent vector.
pub fn[T] ImVec::new() -> ImVec[T] {
  { root: None, len: 0, shift: 0, }
}

///|
/// Builds a persistent vector from `values` via transient batching.
pub fn[T] ImVec::from_array(values : ArrayView[T]) -> ImVec[T] {
  let t : TransientVec[T] = TransientVec::new()
  for v in values {
    t.push(v)
  }
  t.persistent()
}

///|
/// Builds a persistent vector from an iterator.
pub fn[T] ImVec::from_iter(values : Iter[T]) -> ImVec[T] {
  let t : TransientVec[T] = TransientVec::new()
  for v in values {
    t.push(v)
  }
  t.persistent()
}

///|
/// Number of elements held.
pub fn[T] ImVec::length(self : ImVec[T]) -> Int32 {
  self.len
}

///|
/// Whether the vector is empty.
pub fn[T] ImVec::is_empty(self : ImVec[T]) -> Bool {
  self.len == 0
}

///|
/// Tree height (number of levels; `0` for empty, `1` for a single leaf).
pub fn[T] ImVec::height(self : ImVec[T]) -> Int32 {
  match self.root {
    None => 0
    Some(_) => self.shift / rrb_bits + 1
  }
}

///|
/// The element at `index`, or `None` if out of bounds.
pub fn[T] ImVec::get(self : ImVec[T], index : Int32) -> T? {
  if index < 0 || index >= self.len {
    return None
  }
  match self.root {
    None => None
    Some(r) => Some(rrb_get(r, self.shift, index))
  }
}

///|
/// The element at `index`; aborts with callsite location if out of bounds.
#callsite(autofill(loc))
pub fn[T] ImVec::at(self : ImVec[T], index : Int32, loc~ : SourceLoc) -> T {
  match self.get(index) {
    Some(v) => v
    None =>
      abort("\{loc}: moonstl: ImVec index \{index} outside 0..\{self.len}")
  }
}

///|
/// Indexing operator alias for `ImVec::at`.
#alias("_[_]")
pub fn[T] ImVec::index(self : ImVec[T], index : Int32) -> T {
  self.at(index)
}

///|
/// Returns a new vector with `index` replaced by `value`, leaving `self`
/// unchanged. Aborts with callsite location when out of bounds.
#callsite(autofill(loc))
pub fn[T] ImVec::set(
  self : ImVec[T],
  index : Int32,
  value : T,
  loc~ : SourceLoc,
) -> ImVec[T] {
  if index < 0 || index >= self.len {
    abort("\{loc}: moonstl: ImVec index \{index} outside 0..\{self.len}")
  }
  match self.root {
    None => abort("\{loc}: moonstl: ImVec is empty")
    Some(r) =>
      {
        root: Some(rrb_set(r, self.shift, index, value)),
        len: self.len,
        shift: self.shift,
      }
  }
}

///|
/// Returns a new vector with `value` appended at the end.
pub fn[T] ImVec::push(self : ImVec[T], value : T) -> ImVec[T] {
  match self.root {
    None => { root: Some(Leaf([value])), len: 1, shift: 0, }
    Some(r) => {
      let (updated, overflow) = rrb_push(r, self.shift, value)
      match overflow {
        None => { root: Some(updated), len: self.len + 1, shift: self.shift, }
        Some(extra) => {
          let next_shift = self.shift + rrb_bits
          {
            root: Some(make_branch([updated, extra], next_shift)),
            len: self.len + 1,
            shift: next_shift,
          }
        }
      }
    }
  }
}

///|
/// Removes and returns the last element alongside the new shorter vector, or
/// `None` if empty.
pub fn[T] ImVec::pop(self : ImVec[T]) -> (ImVec[T], T)? {
  match self.root {
    None => None
    Some(r) => {
      let (updated, popped) = rrb_pop(r, self.shift)
      match updated {
        None => Some((ImVec::new(), popped))
        Some(next_root) => {
          let (shrunk, next_shift) = shrink_root(next_root, self.shift)
          Some(
            (
              { root: Some(shrunk), len: self.len - 1, shift: next_shift, },
              popped,
            ),
          )
        }
      }
    }
  }
}

///|
/// Concatenates `self` and `other` in O(log N) time with structural sharing.
pub fn[T] ImVec::concat(self : ImVec[T], other : ImVec[T]) -> ImVec[T] {
  match (self.root, other.root) {
    (None, _) => other
    (_, None) => self
    (Some(lr), Some(rr)) => {
      let max_shift = if self.shift > other.shift {
        self.shift
      } else {
        other.shift
      }
      let roots = concat_trees(lr, self.shift, rr, other.shift)
      if roots.length() == 1 {
        let (shrunk, sh) = shrink_root(roots[0], max_shift)
        { root: Some(shrunk), len: self.len + other.len, shift: sh, }
      } else {
        let next_shift = max_shift + rrb_bits
        let (shrunk, sh) = shrink_root(
          make_branch(roots, next_shift),
          next_shift,
        )
        { root: Some(shrunk), len: self.len + other.len, shift: sh, }
      }
    }
  }
}

///|
/// Persistent O(log N) slice `self[start:end]`, clamped to `[0, length]`.
#alias("_[_:_]")
pub fn[T] ImVec::slice(
  self : ImVec[T],
  start~ : Int32 = 0,
  end? : Int32,
) -> ImVec[T] {
  let lo = if start < 0 {
    0
  } else if start > self.len {
    self.len
  } else {
    start
  }
  let hi_raw = match end {
    Some(e) => e
    None => self.len
  }
  let hi = if hi_raw < lo {
    lo
  } else if hi_raw > self.len {
    self.len
  } else {
    hi_raw
  }
  if lo >= hi {
    return ImVec::new()
  }
  if lo == 0 && hi == self.len {
    return self
  }
  match self.root {
    None => ImVec::new()
    Some(r) => {
      let taken = if hi < self.len { rrb_take(r, self.shift, hi) } else { r }
      let dropped = if lo > 0 { rrb_drop(taken, self.shift, lo) } else { taken }
      let (shrunk, sh) = shrink_root(dropped, self.shift)
      { root: Some(shrunk), len: hi - lo, shift: sh, }
    }
  }
}

///|
/// Splits the vector persistently at `index` into `(prefix, suffix)`.
pub fn[T] ImVec::split_at(
  self : ImVec[T],
  index : Int32,
) -> (ImVec[T], ImVec[T]) {
  (self.slice(start=0, end=index), self.slice(start=index))
}

///|
/// Copies all elements into a plain array.
pub fn[T] ImVec::to_array(self : ImVec[T]) -> Array[T] {
  let out : Array[T] = Array(capacity=self.len)
  self.step_fold(fn(x) {
    out.push(x)
    true
  })
  out
}

///|
/// Iterates elements from index 0 to `length() - 1`.
pub fn[T] ImVec::iter(self : ImVec[T]) -> Iter[T] {
  self.to_array().iter()
}

///|
/// Early-exit push traversal over elements.
pub fn[T] ImVec::step_fold(self : ImVec[T], visit : (T) -> Bool) -> Unit {
  match self.root {
    None => ()
    Some(r) => ignore(rrb_visit(r, visit))
  }
}

///|
/// Returns a `@spec.StepFold[T]` view.
pub fn[T] ImVec::steps(self : ImVec[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub impl[T] @spec.Foldable for ImVec[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
/// Creates a mutable `TransientVec` initialized with `self`'s elements for
/// fast batch updates before freezing back with `persistent()`.
pub fn[T] ImVec::transient(self : ImVec[T]) -> TransientVec[T] {
  { items: self.to_array(), }
}

///|
pub impl[T : Eq] Eq for ImVec[T] with fn equal(self, other) {
  if self.len != other.len {
    return false
  }
  self.to_array() == other.to_array()
}

///|
pub extend ImVec with Eq::{equal, not_equal}

///|
pub impl[T] Default for ImVec[T] with fn default() {
  ImVec::new()
}

///|
pub extend ImVec with Default::{default}
