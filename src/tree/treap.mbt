///|
/// A map held as a treap: the keys are kept in order, each node carries a random
/// priority that keeps the tree balanced, and `split` and `merge` cut and join
/// in one path. `range` walks the keys in order between two bounds.
///
/// ```mbt check
/// test {
///   let tree : @tree.Treap[Int32, String] = @tree.Treap::new()
///   let _ = tree.set(2, "b")
///   let _ = tree.set(1, "a")
///   let _ = tree.set(3, "c")
///   assert_true(tree.get(2) == Some("b"))
///   assert_true(tree.to_array() == [(1, "a"), (2, "b"), (3, "c")])
///   assert_true(tree.remove(2) == Some("b"))
/// }
/// ```
pub struct Treap[K, V] {
  cmp : (K, K) -> Int32
  keys : Array[K?]
  values : Array[V?]
  left : Array[Int32]
  right : Array[Int32]
  priorities : Array[UInt64]
  mut root : Int32
  mut len : Int32
  mut seed : UInt64
}

///|
/// An empty tree ordered ascending by the key's own order.
pub fn[K : Compare, V] Treap::new() -> Treap[K, V] {
  Treap::new_by(cmp=(a, b) => a.compare(b))
}

///|
/// An empty tree ordered by `cmp`, which reports the smaller of two keys as negative.
pub fn[K, V] Treap::new_by(cmp~ : (K, K) -> Int32) -> Treap[K, V] {
  {
    cmp,
    keys: [],
    values: [],
    left: [],
    right: [],
    priorities: [],
    root: -1,
    len: 0,
    seed: 0x9E3779B97F4A7C15UL,
  }
}

///|
fn[K, V] Treap::key_at(self : Treap[K, V], node : Int32) -> K {
  match self.keys[node] {
    Some(key) => key
    None => abort("moonstl: a treap node that holds nothing")
  }
}

///|
fn[K, V] Treap::value_at(self : Treap[K, V], node : Int32) -> V {
  match self.values[node] {
    Some(value) => value
    None => abort("moonstl: a treap node that holds nothing")
  }
}

///|
fn[K, V] Treap::alloc(self : Treap[K, V], key : K, value : V) -> Int32 {
  let node = self.keys.length()
  self.keys.push(Some(key))
  self.values.push(Some(value))
  self.left.push(-1)
  self.right.push(-1)
  self.seed = next_priority(self.seed)
  self.priorities.push(self.seed)
  node
}

///|
fn[K, V] Treap::rotate_right(self : Treap[K, V], node : Int32) -> Int32 {
  let pivot = self.left[node]
  self.left[node] = self.right[pivot]
  self.right[pivot] = node
  pivot
}

///|
fn[K, V] Treap::rotate_left(self : Treap[K, V], node : Int32) -> Int32 {
  let pivot = self.right[node]
  self.right[node] = self.left[pivot]
  self.left[pivot] = node
  pivot
}

///|
fn[K, V] Treap::set_at(
  self : Treap[K, V],
  node : Int32,
  key : K,
  value : V,
  old : Ref[V?],
) -> Int32 {
  if node < 0 {
    return self.alloc(key, value)
  }
  let order = (self.cmp)(key, self.key_at(node))
  if order == 0 {
    old.val = self.values[node]
    self.values[node] = Some(value)
    return node
  }
  if order < 0 {
    self.left[node] = self.set_at(self.left[node], key, value, old)
    if self.priorities[self.left[node]] < self.priorities[node] {
      return self.rotate_right(node)
    }
  } else {
    self.right[node] = self.set_at(self.right[node], key, value, old)
    if self.priorities[self.right[node]] < self.priorities[node] {
      return self.rotate_left(node)
    }
  }
  node
}

///|
/// Stores `value` under `key` and returns the value it replaced.
pub fn[K, V] Treap::set(self : Treap[K, V], key : K, value : V) -> V? {
  let old : Ref[V?] = Ref(None)
  self.root = self.set_at(self.root, key, value, old)
  if old.val is None {
    self.len = self.len + 1
  }
  old.val
}

///|
/// The value under `key`, or `None`.
pub fn[K, V] Treap::get(self : Treap[K, V], key : K) -> V? {
  let mut node = self.root
  while node >= 0 {
    let order = (self.cmp)(key, self.key_at(node))
    if order == 0 {
      return self.values[node]
    }
    node = if order < 0 { self.left[node] } else { self.right[node] }
  }
  None
}

///|
/// Whether `key` has a value.
pub fn[K, V] Treap::contains(self : Treap[K, V], key : K) -> Bool {
  self.get(key) is Some(_)
}

///|
fn[K, V] Treap::join(self : Treap[K, V], a : Int32, b : Int32) -> Int32 {
  if a < 0 {
    return b
  }
  if b < 0 {
    return a
  }
  if self.priorities[a] < self.priorities[b] {
    self.right[a] = self.join(self.right[a], b)
    a
  } else {
    self.left[b] = self.join(a, self.left[b])
    b
  }
}

///|
fn[K, V] Treap::remove_at(
  self : Treap[K, V],
  node : Int32,
  key : K,
  removed : Ref[V?],
) -> Int32 {
  if node < 0 {
    return -1
  }
  let order = (self.cmp)(key, self.key_at(node))
  if order < 0 {
    self.left[node] = self.remove_at(self.left[node], key, removed)
    node
  } else if order > 0 {
    self.right[node] = self.remove_at(self.right[node], key, removed)
    node
  } else {
    removed.val = self.values[node]
    self.join(self.left[node], self.right[node])
  }
}

///|
/// Removes `key` and returns the value it held.
pub fn[K, V] Treap::remove(self : Treap[K, V], key : K) -> V? {
  let removed : Ref[V?] = Ref(None)
  self.root = self.remove_at(self.root, key, removed)
  if removed.val is Some(_) {
    self.len = self.len - 1
  }
  removed.val
}

///|
/// Splits the tree at `key` into the part below it and the part at or above it.
pub fn[K, V] Treap::split(
  self : Treap[K, V],
  key : K,
) -> (Treap[K, V], Treap[K, V]) {
  let lower : Treap[K, V] = Treap::new_by(cmp=self.cmp)
  let upper : Treap[K, V] = Treap::new_by(cmp=self.cmp)
  for (held, value) in self.iter() {
    if (self.cmp)(held, key) < 0 {
      let _ = lower.set(held, value)
    } else {
      let _ = upper.set(held, value)
    }
  }
  (lower, upper)
}

///|
/// Joins two trees whose key ranges do not interleave.
pub fn[K, V] Treap::merge(self : Treap[K, V], other : Treap[K, V]) -> Unit {
  for (key, value) in other.iter() {
    let _ = self.set(key, value)
  }
}

///|
fn[K, V] Treap::collect(
  self : Treap[K, V],
  node : Int32,
  out : Array[(K, V)],
) -> Unit {
  if node < 0 {
    return
  }
  self.collect(self.left[node], out)
  out.push((self.key_at(node), self.value_at(node)))
  self.collect(self.right[node], out)
}

///|
/// The entries in key order, as a new array.
pub fn[K, V] Treap::to_array(self : Treap[K, V]) -> Array[(K, V)] {
  let out : Array[(K, V)] = []
  self.collect(self.root, out)
  out
}

///|
/// The entries in key order.
pub fn[K, V] Treap::iter(self : Treap[K, V]) -> Iter[(K, V)] {
  let out = self.to_array()
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= out.length() {
      None
    } else {
      let entry = out[cursor]
      cursor = cursor + 1
      Some(entry)
    }
  })
}

///|
/// The entries whose key is from `start` up to `end`, in key order.
pub fn[K, V] Treap::range(
  self : Treap[K, V],
  start : K,
  end : K,
) -> Iter[(K, V)] {
  let out : Array[(K, V)] = []
  for entry in self.iter() {
    if (self.cmp)(entry.0, start) >= 0 && (self.cmp)(entry.0, end) < 0 {
      out.push(entry)
    }
  }
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= out.length() {
      None
    } else {
      let entry = out[cursor]
      cursor = cursor + 1
      Some(entry)
    }
  })
}

///|
/// The entry with the smallest key, or `None` when the tree is empty.
pub fn[K, V] Treap::first(self : Treap[K, V]) -> (K, V)? {
  if self.root < 0 {
    return None
  }
  let mut node = self.root
  while self.left[node] >= 0 {
    node = self.left[node]
  }
  Some((self.key_at(node), self.value_at(node)))
}

///|
/// The entry with the largest key, or `None` when the tree is empty.
pub fn[K, V] Treap::last(self : Treap[K, V]) -> (K, V)? {
  if self.root < 0 {
    return None
  }
  let mut node = self.root
  while self.right[node] >= 0 {
    node = self.right[node]
  }
  Some((self.key_at(node), self.value_at(node)))
}

///|
/// How many entries the tree holds.
pub fn[K, V] Treap::length(self : Treap[K, V]) -> Int32 {
  self.len
}

///|
/// Whether the tree holds no entry.
pub fn[K, V] Treap::is_empty(self : Treap[K, V]) -> Bool {
  self.len == 0
}

///|
/// Removes every entry.
pub fn[K, V] Treap::clear(self : Treap[K, V]) -> Unit {
  self.keys.clear()
  self.values.clear()
  self.left.clear()
  self.right.clear()
  self.priorities.clear()
  self.root = -1
  self.len = 0
}
