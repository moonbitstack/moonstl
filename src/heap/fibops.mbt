///|
fn[T] FibonacciHeap::locate(
  self : FibonacciHeap[T],
  key : HeapKey[T],
) -> Int32? {
  if key.index < 0 || key.index >= self.values.length() {
    return None
  }
  if self.generations[key.index] != key.generation ||
    self.values[key.index] is None {
    return None
  }
  Some(key.index)
}

///|
/// The value behind `key`, or `None` when the handle no longer names an entry.
pub fn[T] FibonacciHeap::get(self : FibonacciHeap[T], key : HeapKey[T]) -> T? {
  match self.locate(key) {
    Some(node) => self.values[node]
    None => None
  }
}

///|
/// Whether `key` still names an entry.
pub fn[T] FibonacciHeap::contains(
  self : FibonacciHeap[T],
  key : HeapKey[T],
) -> Bool {
  self.locate(key) is Some(_)
}

///|
/// Lowers the key of an entry that is already in the heap: a node that drops
/// below its parent is cut loose, which costs nothing to undo later because the
/// pop consolidates anyway. Refuses a value that is not a decrease.
pub fn[T] FibonacciHeap::decrease_key(
  self : FibonacciHeap[T],
  key : HeapKey[T],
  value : T,
) -> Bool {
  match self.locate(key) {
    Some(node) => {
      if (self.cmp)(value, self.value(node)) >= 0 {
        return false
      }
      self.values[node] = Some(value)
      let parent = self.parents[node]
      if parent >= 0 && self.precedes(node, parent) {
        self.cut(node, parent)
        self.cascading_cut(parent)
      }
      if self.min >= 0 && self.precedes(node, self.min) {
        self.min = node
      }
      true
    }
    None => false
  }
}

///|
/// Replaces the value whatever its direction: a node whose value no longer fits
/// under its parent is cut loose and the ancestors are repaired as a
/// `decrease_key` would repair them.
pub fn[T] FibonacciHeap::update(
  self : FibonacciHeap[T],
  key : HeapKey[T],
  value : T,
) -> Bool {
  match self.locate(key) {
    Some(node) => {
      self.values[node] = Some(value)
      let parent = self.parents[node]
      if parent >= 0 && self.precedes(node, parent) {
        self.cut(node, parent)
        self.cascading_cut(parent)
      }
      if self.min >= 0 && self.precedes(node, self.min) {
        self.min = node
      }
      true
    }
    None => false
  }
}

///|
/// Removes the entry `key` names and returns its value, leaving the rest of the heap ordered.
pub fn[T] FibonacciHeap::remove_at(
  self : FibonacciHeap[T],
  key : HeapKey[T],
) -> T? {
  match self.locate(key) {
    Some(node) => {
      let value = self.values[node]
      let parent = self.parents[node]
      if parent >= 0 {
        self.cut(node, parent)
        self.cascading_cut(parent)
      }
      self.promote_children(node)
      if self.min == node {
        if self.right[node] == node {
          self.min = -1
        } else {
          self.min = self.right[node]
        }
      }
      self.unlink(node)
      self.release(node)
      self.len = self.len - 1
      if self.min >= 0 && self.len > 0 {
        self.consolidate()
      }
      value
    }
    None => None
  }
}

///|
/// How many entries the heap holds.
pub fn[T] FibonacciHeap::length(self : FibonacciHeap[T]) -> Int32 {
  self.len
}

///|
/// Whether the heap holds no entry.
pub fn[T] FibonacciHeap::is_empty(self : FibonacciHeap[T]) -> Bool {
  self.len == 0
}

///|
/// Removes every entry; the handles issued before it name nothing afterwards.
pub fn[T] FibonacciHeap::clear(self : FibonacciHeap[T]) -> Unit {
  self.values.clear()
  self.parents.clear()
  self.child.clear()
  self.left.clear()
  self.right.clear()
  self.degree.clear()
  self.marked.clear()
  self.generations.clear()
  self.free.clear()
  self.min = -1
  self.len = 0
}

///|
/// The values in slot order, which is not the order they pop in.
pub fn[T] FibonacciHeap::to_array(self : FibonacciHeap[T]) -> Array[T] {
  let out : Array[T] = []
  for value in self.values {
    if value is Some(value) {
      out.push(value)
    }
  }
  out
}

///|
/// Empties the heap and returns its values in pop order.
pub fn[T] FibonacciHeap::into_sorted_array(self : FibonacciHeap[T]) -> Array[T] {
  let out : Array[T] = []
  while self.len > 0 {
    match self.pop() {
      Some(value) => out.push(value)
      None => break
    }
  }
  out
}

///|
/// Takes every entry of `other` into this heap and empties `other`; the handles issued by the other heap do not carry over.
pub fn[T] FibonacciHeap::merge(
  self : FibonacciHeap[T],
  other : FibonacciHeap[T],
) -> Unit {
  // Every node lives in the array of the heap that allocated it, so joining two
  // root lists would leave one heap pointing into the other's storage. The
  // entries are therefore reinserted, which costs O(n log n) rather than the
  // constant time a heap with a shared node pool would spend.
  for value in other.to_array() {
    let _ = self.insert(value)
  }
  other.clear()
}
