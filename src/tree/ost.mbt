// Randomized search trees. A treap keeps the search order in the keys and the
// heap order in a random priority, which is what keeps it balanced on average
// without any bookkeeping on the way back up.

///|
/// The next priority of a treap: splitmix64 over a counter, so the shape of a
/// tree is decided by the seed and replays exactly.
fn next_priority(seed : UInt64) -> UInt64 {
  let mut z = seed * 0x9e3779b97f4a7c15 + 0x9e3779b97f4a7c15
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9
  z = (z ^ (z >> 27)) * 0x94d049bb133111eb
  z ^ (z >> 31)
}

///|
/// A search tree that also answers by position: every node carries the size of
/// its subtree, so `select` and `rank` walk one path instead of counting.
/// Duplicates are not stored. The shape is that of a treap, which is what keeps
/// the depth logarithmic without rebalancing after every insert.
///
/// ```mbt check
/// test {
///   let tree : @tree.OrderStatisticTree[Int32] = @tree.OrderStatisticTree::new()
///   for value in [5, 1, 9, 3] {
///     let _ = tree.insert(value)
///   }
///   assert_true(tree.select(0) == Some(1))
///   assert_true(tree.select(3) == Some(9))
///   assert_true(tree.rank(5) == 2)
///   assert_true(tree.count_range(2, 9) == 2)
/// }
/// ```
pub struct OrderStatisticTree[T] {
  cmp : (T, T) -> Int32
  keys : Array[T?]
  left : Array[Int32]
  right : Array[Int32]
  sizes : Array[Int32]
  priorities : Array[UInt64]
  mut root : Int32
  mut len : Int32
  mut seed : UInt64
}

///|
/// An empty tree ordered ascending by the element's own order.
pub fn[T : Compare] OrderStatisticTree::new() -> OrderStatisticTree[T] {
  OrderStatisticTree::new_by(cmp=(a, b) => a.compare(b))
}

///|
/// An empty tree ordered by `cmp`, which reports the smaller of two elements as negative.
pub fn[T] OrderStatisticTree::new_by(
  cmp~ : (T, T) -> Int32,
) -> OrderStatisticTree[T] {
  {
    cmp,
    keys: [],
    left: [],
    right: [],
    sizes: [],
    priorities: [],
    root: -1,
    len: 0,
    seed: 0x2545F4914F6CDD1DUL,
  }
}

///|
fn[T] OrderStatisticTree::key_at(
  self : OrderStatisticTree[T],
  node : Int32,
) -> T {
  match self.keys[node] {
    Some(key) => key
    None => abort("moonstl: an order-statistic node that holds nothing")
  }
}

///|
fn[T] OrderStatisticTree::size_of(
  self : OrderStatisticTree[T],
  node : Int32,
) -> Int32 {
  if node < 0 {
    0
  } else {
    self.sizes[node]
  }
}

///|
fn[T] OrderStatisticTree::refresh(
  self : OrderStatisticTree[T],
  node : Int32,
) -> Unit {
  self.sizes[node] = 1 +
    self.size_of(self.left[node]) +
    self.size_of(self.right[node])
}

///|
fn[T] OrderStatisticTree::alloc(self : OrderStatisticTree[T], key : T) -> Int32 {
  let node = self.keys.length()
  self.keys.push(Some(key))
  self.left.push(-1)
  self.right.push(-1)
  self.sizes.push(1)
  self.seed = next_priority(self.seed)
  self.priorities.push(self.seed)
  node
}

///|
fn[T] OrderStatisticTree::rotate_right(
  self : OrderStatisticTree[T],
  node : Int32,
) -> Int32 {
  let pivot = self.left[node]
  self.left[node] = self.right[pivot]
  self.right[pivot] = node
  self.refresh(node)
  self.refresh(pivot)
  pivot
}

///|
fn[T] OrderStatisticTree::rotate_left(
  self : OrderStatisticTree[T],
  node : Int32,
) -> Int32 {
  let pivot = self.right[node]
  self.right[node] = self.left[pivot]
  self.left[pivot] = node
  self.refresh(node)
  self.refresh(pivot)
  pivot
}

///|
fn[T] OrderStatisticTree::insert_at(
  self : OrderStatisticTree[T],
  node : Int32,
  key : T,
  added : Ref[Bool],
) -> Int32 {
  if node < 0 {
    added.val = true
    return self.alloc(key)
  }
  let order = (self.cmp)(key, self.key_at(node))
  if order == 0 {
    return node
  }
  if order < 0 {
    self.left[node] = self.insert_at(self.left[node], key, added)
    if self.priorities[self.left[node]] < self.priorities[node] {
      return self.rotate_right(node)
    }
  } else {
    self.right[node] = self.insert_at(self.right[node], key, added)
    if self.priorities[self.right[node]] < self.priorities[node] {
      return self.rotate_left(node)
    }
  }
  self.refresh(node)
  node
}

///|
/// Adds `key` and reports whether it was new; a key already in the tree is left alone.
pub fn[T] OrderStatisticTree::insert(
  self : OrderStatisticTree[T],
  key : T,
) -> Bool {
  let added : Ref[Bool] = Ref(false)
  self.root = self.insert_at(self.root, key, added)
  if added.val {
    self.len = self.len + 1
  }
  added.val
}

///|
fn[T] OrderStatisticTree::remove_at(
  self : OrderStatisticTree[T],
  node : Int32,
  key : T,
  removed : Ref[Bool],
) -> Int32 {
  if node < 0 {
    return -1
  }
  let order = (self.cmp)(key, self.key_at(node))
  if order < 0 {
    self.left[node] = self.remove_at(self.left[node], key, removed)
  } else if order > 0 {
    self.right[node] = self.remove_at(self.right[node], key, removed)
  } else {
    removed.val = true
    let merged = self.merge(self.left[node], self.right[node])
    return merged
  }
  self.refresh(node)
  node
}

///|
fn[T] OrderStatisticTree::merge(
  self : OrderStatisticTree[T],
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
    self.right[a] = self.merge(self.right[a], b)
    self.refresh(a)
    a
  } else {
    self.left[b] = self.merge(a, self.left[b])
    self.refresh(b)
    b
  }
}

///|
/// Removes `key` and reports whether it was there.
pub fn[T] OrderStatisticTree::remove(
  self : OrderStatisticTree[T],
  key : T,
) -> Bool {
  let removed : Ref[Bool] = Ref(false)
  self.root = self.remove_at(self.root, key, removed)
  if removed.val {
    self.len = self.len - 1
  }
  removed.val
}

///|
/// Whether `key` is in the tree.
pub fn[T] OrderStatisticTree::contains(
  self : OrderStatisticTree[T],
  key : T,
) -> Bool {
  let mut node = self.root
  while node >= 0 {
    let order = (self.cmp)(key, self.key_at(node))
    if order == 0 {
      return true
    }
    node = if order < 0 { self.left[node] } else { self.right[node] }
  }
  false
}

///|
/// The element at position `index`, counting from zero.
pub fn[T] OrderStatisticTree::select(
  self : OrderStatisticTree[T],
  index : Int32,
) -> T? {
  if index < 0 || index >= self.len {
    return None
  }
  let mut node = self.root
  let mut remaining = index
  while node >= 0 {
    let left_size = self.size_of(self.left[node])
    if remaining < left_size {
      node = self.left[node]
    } else if remaining == left_size {
      return Some(self.key_at(node))
    } else {
      remaining = remaining - left_size - 1
      node = self.right[node]
    }
  }
  None
}

///|
/// The number of elements smaller than `key`.
pub fn[T] OrderStatisticTree::rank(
  self : OrderStatisticTree[T],
  key : T,
) -> Int32 {
  let mut node = self.root
  let mut count = 0
  while node >= 0 {
    let order = (self.cmp)(key, self.key_at(node))
    if order <= 0 {
      node = self.left[node]
    } else {
      count = count + self.size_of(self.left[node]) + 1
      node = self.right[node]
    }
  }
  count
}

///|
/// How many keys in the tree are smaller than `key`.
pub fn[T] OrderStatisticTree::count_less(
  self : OrderStatisticTree[T],
  key : T,
) -> Int32 {
  self.rank(key)
}

///|
/// The number of elements in `[start, end)`, both ends compared by the tree's
/// own comparator.
pub fn[T] OrderStatisticTree::count_range(
  self : OrderStatisticTree[T],
  start : T,
  end : T,
) -> Int32 {
  let below_start = self.rank(start)
  let below_end = self.rank(end)
  if below_end < below_start {
    0
  } else {
    below_end - below_start
  }
}
