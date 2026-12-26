///|
/// Implicit-key randomized Cartesian tree (rope-like sequence treap) supporting
/// expected O(log N) positional insert, delete, split, merge, and lazy range
/// reversal (`reverse(l, r)`).
struct ImplicitTreap[T] {
  values : Array[T]
  left : Array[Int32]
  right : Array[Int32]
  sizes : Array[Int32]
  priorities : Array[UInt64]
  rev : Array[Bool]
  mut root : Int32
  mut seed : UInt64
}

///|
/// Creates an empty implicit-key treap.
pub fn[T] ImplicitTreap::new(
  seed~ : UInt64 = 0x517CC1B727220A95UL,
) -> ImplicitTreap[T] {
  {
    values: [],
    left: [],
    right: [],
    sizes: [],
    priorities: [],
    rev: [],
    root: -1,
    seed,
  }
}

///|
/// Builds an implicit-key treap containing `values` in order.
pub fn[T] ImplicitTreap::from_array(
  values : ArrayView[T],
  seed~ : UInt64 = 0x517CC1B727220A95UL,
) -> ImplicitTreap[T] {
  let t : ImplicitTreap[T] = ImplicitTreap::new(seed~)
  for v in values {
    t.push_back(v)
  }
  t
}

///|
fn[T] ImplicitTreap::size_of(self : ImplicitTreap[T], node : Int32) -> Int32 {
  if node < 0 {
    0
  } else {
    self.sizes[node]
  }
}

///|
fn[T] ImplicitTreap::pull(self : ImplicitTreap[T], node : Int32) -> Unit {
  self.sizes[node] = 1 +
    self.size_of(self.left[node]) +
    self.size_of(self.right[node])
}

///|
fn[T] ImplicitTreap::push(self : ImplicitTreap[T], node : Int32) -> Unit {
  if node >= 0 && self.rev[node] {
    self.rev[node] = false
    let l = self.left[node]
    let r = self.right[node]
    self.left[node] = r
    self.right[node] = l
    if l >= 0 {
      self.rev[l] = !self.rev[l]
    }
    if r >= 0 {
      self.rev[r] = !self.rev[r]
    }
  }
}

///|
fn[T] ImplicitTreap::alloc(self : ImplicitTreap[T], value : T) -> Int32 {
  let id = self.values.length()
  self.values.push(value)
  self.left.push(-1)
  self.right.push(-1)
  self.sizes.push(1)
  self.seed = next_priority(self.seed)
  self.priorities.push(self.seed)
  self.rev.push(false)
  id
}

///|
fn[T] ImplicitTreap::split_node(
  self : ImplicitTreap[T],
  node : Int32,
  k : Int32,
) -> (Int32, Int32) {
  if node < 0 {
    return (-1, -1)
  }
  self.push(node)
  let lsz = self.size_of(self.left[node])
  if k <= lsz {
    let (a, b) = self.split_node(self.left[node], k)
    self.left[node] = b
    self.pull(node)
    (a, node)
  } else {
    let (a, b) = self.split_node(self.right[node], k - lsz - 1)
    self.right[node] = a
    self.pull(node)
    (node, b)
  }
}

///|
fn[T] ImplicitTreap::merge_nodes(
  self : ImplicitTreap[T],
  a : Int32,
  b : Int32,
) -> Int32 {
  if a < 0 {
    return b
  }
  if b < 0 {
    return a
  }
  if self.priorities[a] < self.priorities[b] {
    self.push(a)
    self.right[a] = self.merge_nodes(self.right[a], b)
    self.pull(a)
    a
  } else {
    self.push(b)
    self.left[b] = self.merge_nodes(a, self.left[b])
    self.pull(b)
    b
  }
}

///|
/// Number of elements in the sequence.
pub fn[T] ImplicitTreap::length(self : ImplicitTreap[T]) -> Int32 {
  self.size_of(self.root)
}

///|
/// Whether the sequence is empty.
pub fn[T] ImplicitTreap::is_empty(self : ImplicitTreap[T]) -> Bool {
  self.root < 0
}

///|
/// Appends `value` to the end in O(log N).
pub fn[T] ImplicitTreap::push_back(self : ImplicitTreap[T], value : T) -> Unit {
  let node = self.alloc(value)
  self.root = self.merge_nodes(self.root, node)
}

///|
/// Prepends `value` to the front in O(log N).
pub fn[T] ImplicitTreap::push_front(self : ImplicitTreap[T], value : T) -> Unit {
  let node = self.alloc(value)
  self.root = self.merge_nodes(node, self.root)
}

///|
/// Inserts `value` at positional `index` (clamped to `[0, length]`) in O(log N).
pub fn[T] ImplicitTreap::insert(
  self : ImplicitTreap[T],
  index : Int32,
  value : T,
) -> Unit {
  let len = self.length()
  let pos = if index < 0 { 0 } else if index > len { len } else { index }
  let (a, b) = self.split_node(self.root, pos)
  let node = self.alloc(value)
  self.root = self.merge_nodes(self.merge_nodes(a, node), b)
}

///|
/// Removes and returns the element at `index`, or `None` if out of bounds.
pub fn[T] ImplicitTreap::remove(self : ImplicitTreap[T], index : Int32) -> T? {
  if index < 0 || index >= self.length() {
    return None
  }
  let (a, rest) = self.split_node(self.root, index)
  let (mid, b) = self.split_node(rest, 1)
  self.root = self.merge_nodes(a, b)
  if mid < 0 {
    None
  } else {
    Some(self.values[mid])
  }
}

///|
/// Reverses the half-open slice `[start, end)` in O(log N) using lazy pushdown.
pub fn[T] ImplicitTreap::reverse(
  self : ImplicitTreap[T],
  start : Int32,
  end : Int32,
) -> Unit {
  let len = self.length()
  let lo = if start < 0 { 0 } else if start > len { len } else { start }
  let hi = if end < lo { lo } else if end > len { len } else { end }
  if hi - lo <= 1 {
    return
  }
  let (a, rest) = self.split_node(self.root, lo)
  let (mid, b) = self.split_node(rest, hi - lo)
  if mid >= 0 {
    self.rev[mid] = !self.rev[mid]
  }
  self.root = self.merge_nodes(self.merge_nodes(a, mid), b)
}

///|
/// Reads the element at `index`, or `None` if out of bounds.
pub fn[T] ImplicitTreap::get(self : ImplicitTreap[T], index : Int32) -> T? {
  if index < 0 || index >= self.length() {
    return None
  }
  let mut cur = self.root
  let mut k = index
  while cur >= 0 {
    self.push(cur)
    let lsz = self.size_of(self.left[cur])
    if k < lsz {
      cur = self.left[cur]
    } else if k == lsz {
      return Some(self.values[cur])
    } else {
      k = k - lsz - 1
      cur = self.right[cur]
    }
  }
  None
}

///|
/// Reads the element at `index`, aborting with callsite location if out of bounds.
#callsite(autofill(loc))
pub fn[T] ImplicitTreap::at(
  self : ImplicitTreap[T],
  index : Int32,
  loc~ : SourceLoc,
) -> T {
  match self.get(index) {
    Some(v) => v
    None => abort("\{loc}: moonstl: ImplicitTreap index \{index} out of bounds")
  }
}

///|
/// Indexing operator alias for `ImplicitTreap::at`.
#alias("_[_]")
pub fn[T] ImplicitTreap::index(self : ImplicitTreap[T], index : Int32) -> T {
  self.at(index)
}

///|
/// Splits into `(prefix, suffix)` at positional `index` (clamped to `[0, length]`).
pub fn[T] ImplicitTreap::split(
  self : ImplicitTreap[T],
  index : Int32,
) -> (ImplicitTreap[T], ImplicitTreap[T]) {
  let arr = self.to_array()
  let pos = if index < 0 {
    0
  } else if index > arr.length() {
    arr.length()
  } else {
    index
  }
  (
    ImplicitTreap::from_array(arr[:pos], seed=self.seed),
    ImplicitTreap::from_array(arr[pos:], seed=next_priority(self.seed)),
  )
}

///|
/// Appends all elements of `other` onto `self` and clears `other`.
pub fn[T] ImplicitTreap::merge(
  self : ImplicitTreap[T],
  other : ImplicitTreap[T],
) -> Unit {
  for v in other.to_array() {
    self.push_back(v)
  }
  other.root = -1
}

///|
fn[T] ImplicitTreap::collect(
  self : ImplicitTreap[T],
  node : Int32,
  out : Array[T],
) -> Unit {
  if node < 0 {
    return
  }
  self.push(node)
  self.collect(self.left[node], out)
  out.push(self.values[node])
  self.collect(self.right[node], out)
}

///|
/// Materializes the sequence in order into a new array.
pub fn[T] ImplicitTreap::to_array(self : ImplicitTreap[T]) -> Array[T] {
  let out : Array[T] = Array(capacity=self.length())
  self.collect(self.root, out)
  out
}

///|
/// Iterates elements in positional order.
pub fn[T] ImplicitTreap::iter(self : ImplicitTreap[T]) -> Iter[T] {
  self.to_array().iter()
}

///|
/// Early-exit push traversal over `ImplicitTreap`.
pub fn[T] ImplicitTreap::step_fold(
  self : ImplicitTreap[T],
  visit : (T) -> Bool,
) -> Unit {
  @spec.StepFold::from_array(self.to_array()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view.
pub fn[T] ImplicitTreap::steps(self : ImplicitTreap[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub impl[T] @spec.Foldable for ImplicitTreap[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}
