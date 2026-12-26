///|
/// Mutable batch builder that constructs a dense 32-way RRB-Vector in linear
/// time when frozen with `persistent()`.
struct TransientVec[T] {
  items : Array[T]
}

///|
/// An empty transient vector builder.
pub fn[T] TransientVec::new(capacity~ : Int32 = 0) -> TransientVec[T] {
  let items : Array[T] = []
  if capacity > 0 {
    items.reserve_capacity(capacity)
  }
  { items, }
}

///|
/// Appends `value` in amortized O(1).
pub fn[T] TransientVec::push(self : TransientVec[T], value : T) -> Unit {
  self.items.push(value)
}

///|
/// Appends every element of `values`.
pub fn[T] TransientVec::push_all(
  self : TransientVec[T],
  values : ArrayView[T],
) -> Unit {
  for v in values {
    self.items.push(v)
  }
}

///|
/// Removes and returns the last element, or `None` if empty.
pub fn[T] TransientVec::pop(self : TransientVec[T]) -> T? {
  self.items.pop()
}

///|
/// Reads the element at `index`, or `None` if out of bounds.
pub fn[T] TransientVec::get(self : TransientVec[T], index : Int32) -> T? {
  self.items.get(index)
}

///|
/// Replaces the element at `index`; reports whether `index` was in bounds.
pub fn[T] TransientVec::set(
  self : TransientVec[T],
  index : Int32,
  value : T,
) -> Bool {
  if index < 0 || index >= self.items.length() {
    false
  } else {
    self.items[index] = value
    true
  }
}

///|
/// Current number of elements in the transient builder.
pub fn[T] TransientVec::length(self : TransientVec[T]) -> Int32 {
  self.items.length()
}

///|
/// Freezes the transient buffer into an immutable, dense 32-way `ImVec[T]` in
/// O(N) time with optimal tree height.
pub fn[T] TransientVec::persistent(self : TransientVec[T]) -> ImVec[T] {
  let n = self.items.length()
  if n == 0 {
    return ImVec::new()
  }
  let mut nodes : Array[RrbNode[T]] = []
  let mut i = 0
  while i < n {
    let end = if i + rrb_branch < n { i + rrb_branch } else { n }
    let leaf : Array[T] = Array(capacity=end - i)
    for j in i..<end {
      leaf.push(self.items[j])
    }
    nodes.push(Leaf(leaf))
    i = end
  }
  let mut shift = 0
  while nodes.length() > 1 {
    shift = shift + rrb_bits
    let next : Array[RrbNode[T]] = []
    let mut j = 0
    while j < nodes.length() {
      let end = if j + rrb_branch < nodes.length() {
        j + rrb_branch
      } else {
        nodes.length()
      }
      let chunk : Array[RrbNode[T]] = Array(capacity=end - j)
      for k in j..<end {
        chunk.push(nodes[k])
      }
      next.push(make_branch(chunk, shift))
      j = end
    }
    nodes = next
  }
  { root: Some(nodes[0]), len: n, shift, }
}
