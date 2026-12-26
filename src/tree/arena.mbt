///|
/// A handle to one node of an `ArenaTree`: the slot the node occupies and the
/// generation of that slot when the handle was handed out, so a handle to a
/// removed node reads as absent rather than reaching whoever took the slot.
#derive(Eq, Hash, Debug)
pub(all) struct TreeId {
  index : Int32
  generation : UInt32
}

///|
pub extend TreeId with Eq::{equal, not_equal}

///|
pub extend TreeId with Hash::{hash, hash_combine}

///|
pub extend TreeId with Debug::{to_repr}

///|
/// A tree whose nodes live in one arena and are reached by id: a node knows its
/// parent, its first and last child, and its two siblings, so every step of a
/// walk is a field read and no pointer chases the allocator. Children are kept
/// in insertion order, and `sort_children` reorders them by their own values.
///
/// ```mbt check
/// test {
///   let tree : @tree.ArenaTree[String] = @tree.ArenaTree::new()
///   let root = tree.add("root")
///   let a = tree.add_child(root, "a")
///   let _ = tree.add_child(root, "b")
///   let _ = tree.add_child(a, "a1")
///   assert_true(tree.length() == 4)
///   assert_true(tree.children(root).length() == 2)
///   assert_true(tree.descendants(root).to_array().length() == 3)
///   assert_true(tree.remove(a) == Some("a"))
///   assert_true(tree.length() == 2)
/// }
/// ```
pub struct ArenaTree[T] {
  values : Array[T?]
  generations : Array[UInt32]
  free : Array[Int32]
  parents : Array[Int32]
  first_child : Array[Int32]
  last_child : Array[Int32]
  previous : Array[Int32]
  next : Array[Int32]
  mut root : Int32
  mut len : Int32
}

///|
/// An empty tree.
pub fn[T] ArenaTree::new() -> ArenaTree[T] {
  {
    values: [],
    generations: [],
    free: [],
    parents: [],
    first_child: [],
    last_child: [],
    previous: [],
    next: [],
    root: -1,
    len: 0,
  }
}

///|
/// Stores a value in a fresh slot and returns the id of the unlinked node.
fn[T] ArenaTree::alloc(self : ArenaTree[T], value : T) -> Int32 {
  let slot = match self.free.pop() {
    Some(slot) => {
      self.values[slot] = Some(value)
      slot
    }
    None => {
      self.values.push(Some(value))
      self.generations.push(0U)
      self.parents.push(-1)
      self.first_child.push(-1)
      self.last_child.push(-1)
      self.previous.push(-1)
      self.next.push(-1)
      self.values.length() - 1
    }
  }
  self.parents[slot] = -1
  self.first_child[slot] = -1
  self.last_child[slot] = -1
  self.previous[slot] = -1
  self.next[slot] = -1
  self.len = self.len + 1
  slot
}

///|
fn[T] ArenaTree::alive(self : ArenaTree[T], id : TreeId) -> Bool {
  id.index >= 0 &&
  id.index < self.values.length() &&
  self.generations[id.index] == id.generation &&
  self.values[id.index] is Some(_)
}

///|
fn[T] ArenaTree::id_of(self : ArenaTree[T], slot : Int32) -> TreeId {
  { index: slot, generation: self.generations[slot], }
}

///|
/// Links `slot` as the last child of `parent`.
fn[T] ArenaTree::link_last(
  self : ArenaTree[T],
  parent : Int32,
  slot : Int32,
) -> Unit {
  self.parents[slot] = parent
  self.previous[slot] = self.last_child[parent]
  self.next[slot] = -1
  if self.last_child[parent] >= 0 {
    self.next[self.last_child[parent]] = slot
  } else {
    self.first_child[parent] = slot
  }
  self.last_child[parent] = slot
}

///|
/// Links `slot` as the first child of `parent`.
fn[T] ArenaTree::link_first(
  self : ArenaTree[T],
  parent : Int32,
  slot : Int32,
) -> Unit {
  self.parents[slot] = parent
  self.previous[slot] = -1
  self.next[slot] = self.first_child[parent]
  if self.first_child[parent] >= 0 {
    self.previous[self.first_child[parent]] = slot
  } else {
    self.last_child[parent] = slot
  }
  self.first_child[parent] = slot
}

///|
/// Unlinks `slot` from its parent, keeping its own children.
fn[T] ArenaTree::unlink_node(self : ArenaTree[T], slot : Int32) -> Unit {
  let parent = self.parents[slot]
  if parent >= 0 {
    if self.first_child[parent] == slot {
      self.first_child[parent] = self.next[slot]
    }
    if self.last_child[parent] == slot {
      self.last_child[parent] = self.previous[slot]
    }
  } else if self.root == slot {
    self.root = self.next[slot]
  }
  if self.previous[slot] >= 0 {
    self.next[self.previous[slot]] = self.next[slot]
  }
  if self.next[slot] >= 0 {
    self.previous[self.next[slot]] = self.previous[slot]
  }
  self.parents[slot] = -1
  self.previous[slot] = -1
  self.next[slot] = -1
}

///|
/// Adds a detached node, which becomes a root of its own.
pub fn[T] ArenaTree::add(self : ArenaTree[T], value : T) -> TreeId {
  let slot = self.alloc(value)
  if self.root < 0 {
    self.root = slot
  } else {
    let mut last = self.root
    while self.next[last] >= 0 {
      last = self.next[last]
    }
    self.next[last] = slot
    self.previous[slot] = last
  }
  self.id_of(slot)
}

///|
/// Adds a child at the end of `parent`'s children and returns its id; a parent that is no longer in the tree yields the null id.
pub fn[T] ArenaTree::add_child(
  self : ArenaTree[T],
  parent : TreeId,
  value : T,
) -> TreeId {
  if !self.alive(parent) {
    return { index: -1, generation: 0U, }
  }
  let slot = self.alloc(value)
  self.link_last(parent.index, slot)
  self.id_of(slot)
}

///|
/// Adds a child at the front of `parent`'s children and returns its id; a parent that is no longer in the tree yields the null id.
pub fn[T] ArenaTree::prepend_child(
  self : ArenaTree[T],
  parent : TreeId,
  value : T,
) -> TreeId {
  if !self.alive(parent) {
    return { index: -1, generation: 0U, }
  }
  let slot = self.alloc(value)
  self.link_first(parent.index, slot)
  self.id_of(slot)
}

///|
/// Adds a sibling just after `sibling` and returns its id; a sibling that is no longer in the tree yields the null id.
pub fn[T] ArenaTree::insert_after(
  self : ArenaTree[T],
  sibling : TreeId,
  value : T,
) -> TreeId {
  if !self.alive(sibling) {
    return { index: -1, generation: 0U, }
  }
  let slot = self.alloc(value)
  let at = sibling.index
  let parent = self.parents[at]
  self.parents[slot] = parent
  self.previous[slot] = at
  self.next[slot] = self.next[at]
  if self.next[at] >= 0 {
    self.previous[self.next[at]] = slot
  } else if parent >= 0 {
    self.last_child[parent] = slot
  }
  self.next[at] = slot
  self.id_of(slot)
}

///|
/// Adds a sibling just before `sibling` and returns its id; a sibling that is no longer in the tree yields the null id.
pub fn[T] ArenaTree::insert_before(
  self : ArenaTree[T],
  sibling : TreeId,
  value : T,
) -> TreeId {
  if !self.alive(sibling) {
    return { index: -1, generation: 0U, }
  }
  let slot = self.alloc(value)
  let at = sibling.index
  let parent = self.parents[at]
  self.parents[slot] = parent
  self.next[slot] = at
  self.previous[slot] = self.previous[at]
  if self.previous[at] >= 0 {
    self.next[self.previous[at]] = slot
  } else if parent >= 0 {
    self.first_child[parent] = slot
  } else if self.root == at {
    self.root = slot
  }
  self.previous[at] = slot
  self.id_of(slot)
}

///|
/// The value behind `id`, or `None` when the id names nothing.
pub fn[T] ArenaTree::get(self : ArenaTree[T], id : TreeId) -> T? {
  if self.alive(id) {
    self.values[id.index]
  } else {
    None
  }
}

///|
/// Replaces the value behind `id` and reports whether the id named a node.
pub fn[T] ArenaTree::set(self : ArenaTree[T], id : TreeId, value : T) -> Bool {
  if self.alive(id) {
    self.values[id.index] = Some(value)
    true
  } else {
    false
  }
}

///|
/// Whether `id` names a node.
pub fn[T] ArenaTree::contains(self : ArenaTree[T], id : TreeId) -> Bool {
  self.alive(id)
}

///|
/// The parent of `id`, or `None` when it is the root or names nothing.
pub fn[T] ArenaTree::parent(self : ArenaTree[T], id : TreeId) -> TreeId? {
  if !self.alive(id) || self.parents[id.index] < 0 {
    None
  } else {
    Some(self.id_of(self.parents[id.index]))
  }
}

///|
/// The first child of `id`, or `None` when it has none.
pub fn[T] ArenaTree::first_child(self : ArenaTree[T], id : TreeId) -> TreeId? {
  if !self.alive(id) || self.first_child[id.index] < 0 {
    None
  } else {
    Some(self.id_of(self.first_child[id.index]))
  }
}

///|
/// The sibling after `id`, or `None` when it is the last child.
pub fn[T] ArenaTree::next_sibling(self : ArenaTree[T], id : TreeId) -> TreeId? {
  if !self.alive(id) || self.next[id.index] < 0 {
    None
  } else {
    Some(self.id_of(self.next[id.index]))
  }
}

///|
/// The sibling before `id`, or `None` when it is the first child.
pub fn[T] ArenaTree::previous_sibling(
  self : ArenaTree[T],
  id : TreeId,
) -> TreeId? {
  if !self.alive(id) || self.previous[id.index] < 0 {
    None
  } else {
    Some(self.id_of(self.previous[id.index]))
  }
}
