///|
/// The smallest key, or `None` when the tree is empty.
pub fn[T] OrderStatisticTree::first(self : OrderStatisticTree[T]) -> T? {
  if self.root < 0 {
    return None
  }
  let mut node = self.root
  while self.left[node] >= 0 {
    node = self.left[node]
  }
  Some(self.key_at(node))
}

///|
/// The largest key, or `None` when the tree is empty.
pub fn[T] OrderStatisticTree::last(self : OrderStatisticTree[T]) -> T? {
  if self.root < 0 {
    return None
  }
  let mut node = self.root
  while self.right[node] >= 0 {
    node = self.right[node]
  }
  Some(self.key_at(node))
}

///|
fn[T] OrderStatisticTree::collect(
  self : OrderStatisticTree[T],
  node : Int32,
  out : Array[T],
) -> Unit {
  if node < 0 {
    return
  }
  self.collect(self.left[node], out)
  out.push(self.key_at(node))
  self.collect(self.right[node], out)
}

///|
/// The keys ascending.
pub fn[T] OrderStatisticTree::iter(self : OrderStatisticTree[T]) -> Iter[T] {
  let out : Array[T] = []
  self.collect(self.root, out)
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= out.length() {
      None
    } else {
      let value = out[cursor]
      cursor = cursor + 1
      Some(value)
    }
  })
}

///|
/// The keys from `start` up to `end`, ascending.
pub fn[T] OrderStatisticTree::range(
  self : OrderStatisticTree[T],
  start : T,
  end : T,
) -> Iter[T] {
  let out : Array[T] = []
  for value in self.iter() {
    if (self.cmp)(value, start) >= 0 && (self.cmp)(value, end) < 0 {
      out.push(value)
    }
  }
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= out.length() {
      None
    } else {
      let value = out[cursor]
      cursor = cursor + 1
      Some(value)
    }
  })
}

///|
/// How many keys the tree holds.
pub fn[T] OrderStatisticTree::length(self : OrderStatisticTree[T]) -> Int32 {
  self.len
}

///|
/// Whether the tree holds no key.
pub fn[T] OrderStatisticTree::is_empty(self : OrderStatisticTree[T]) -> Bool {
  self.len == 0
}

///|
/// Removes every key.
pub fn[T] OrderStatisticTree::clear(self : OrderStatisticTree[T]) -> Unit {
  self.keys.clear()
  self.left.clear()
  self.right.clear()
  self.sizes.clear()
  self.priorities.clear()
  self.root = -1
  self.len = 0
}

///|
/// The keys ascending, as a new array.
pub fn[T] OrderStatisticTree::to_array(
  self : OrderStatisticTree[T],
) -> Array[T] {
  let out : Array[T] = []
  self.collect(self.root, out)
  out
}

///|
/// A copy that owns its arrays: a change to either tree leaves the other alone.
pub fn[T] OrderStatisticTree::copy(
  self : OrderStatisticTree[T],
) -> OrderStatisticTree[T] {
  {
    cmp: self.cmp,
    keys: self.keys.copy(),
    left: self.left.copy(),
    right: self.right.copy(),
    sizes: self.sizes.copy(),
    priorities: self.priorities.copy(),
    root: self.root,
    len: self.len,
    seed: self.seed,
  }
}
