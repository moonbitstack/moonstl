///|
/// The ids of the children, in order.
pub fn[T] ArenaTree::children(
  self : ArenaTree[T],
  id : TreeId,
) -> Array[TreeId] {
  let out : Array[TreeId] = []
  if !self.alive(id) {
    return out
  }
  let mut at = self.first_child[id.index]
  while at >= 0 {
    out.push(self.id_of(at))
    at = self.next[at]
  }
  out
}

///|
/// The siblings of a node, the node itself included, in order.
pub fn[T] ArenaTree::siblings(
  self : ArenaTree[T],
  id : TreeId,
) -> Array[TreeId] {
  let out : Array[TreeId] = []
  if !self.alive(id) {
    return out
  }
  let parent = self.parents[id.index]
  if parent >= 0 {
    return self.children(self.id_of(parent))
  }
  let mut at = self.root
  while at >= 0 {
    out.push(self.id_of(at))
    at = self.next[at]
  }
  out
}

///|
/// The root first, then each ancestor up to it.
pub fn[T] ArenaTree::ancestors(
  self : ArenaTree[T],
  id : TreeId,
) -> Iter[TreeId] {
  let path : Array[TreeId] = []
  if self.alive(id) {
    let mut at = self.parents[id.index]
    while at >= 0 {
      path.push(self.id_of(at))
      at = self.parents[at]
    }
  }
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= path.length() {
      None
    } else {
      let value = path[cursor]
      cursor = cursor + 1
      Some(value)
    }
  })
}

///|
/// The children of a node, and their children, depth first and left to right.
pub fn[T] ArenaTree::descendants(
  self : ArenaTree[T],
  id : TreeId,
) -> Iter[TreeId] {
  let collected = self.preorder_below(id, false)
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= collected.length() {
      None
    } else {
      let value = collected[cursor]
      cursor = cursor + 1
      Some(value)
    }
  })
}

///|
fn[T] ArenaTree::preorder_below(
  self : ArenaTree[T],
  id : TreeId,
  include_self : Bool,
) -> Array[TreeId] {
  let out : Array[TreeId] = []
  if !self.alive(id) {
    return out
  }
  let stack : Array[Int32] = []
  if include_self {
    stack.push(id.index)
  } else {
    let mut at = self.first_child[id.index]
    let children : Array[Int32] = []
    while at >= 0 {
      children.push(at)
      at = self.next[at]
    }
    let mut i = children.length() - 1
    while i >= 0 {
      stack.push(children[i])
      i = i - 1
    }
  }
  while stack.length() > 0 {
    let slot = stack.pop().unwrap()
    out.push(self.id_of(slot))
    let children : Array[Int32] = []
    let mut at = self.first_child[slot]
    while at >= 0 {
      children.push(at)
      at = self.next[at]
    }
    let mut i = children.length() - 1
    while i >= 0 {
      stack.push(children[i])
      i = i - 1
    }
  }
  out
}

///|
/// The whole tree in preorder, the node itself first.
pub fn[T] ArenaTree::preorder(self : ArenaTree[T], id : TreeId) -> Iter[TreeId] {
  let collected = self.preorder_below(id, true)
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= collected.length() {
      None
    } else {
      let value = collected[cursor]
      cursor = cursor + 1
      Some(value)
    }
  })
}

///|
/// The subtree in postorder: every child before its parent.
pub fn[T] ArenaTree::postorder(
  self : ArenaTree[T],
  id : TreeId,
) -> Iter[TreeId] {
  let ordered = self.preorder_below(id, true)
  let reversed : Array[TreeId] = []
  let mut i = ordered.length() - 1
  while i >= 0 {
    reversed.push(ordered[i])
    i = i - 1
  }
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= reversed.length() {
      None
    } else {
      let value = reversed[cursor]
      cursor = cursor + 1
      Some(value)
    }
  })
}

///|
/// Reorders the children of `id` by their own values, keeping the links intact.
pub fn[T] ArenaTree::sort_children(
  self : ArenaTree[T],
  id : TreeId,
  cmp : (T, T) -> Int32,
) -> Unit {
  let children = self.children(id)
  if children.length() < 2 {
    return
  }
  children.sort_by((a, b) => {
    let left = self.values[a.index].unwrap()
    let right = self.values[b.index].unwrap()
    cmp(left, right)
  })
  let parent = id.index
  self.first_child[parent] = -1
  self.last_child[parent] = -1
  for child in children {
    self.parents[child.index] = -1
    self.previous[child.index] = -1
    self.next[child.index] = -1
  }
  for child in children {
    self.link_last(parent, child.index)
  }
}

///|
/// Removes the node and everything below it, returning the value that was on it.
pub fn[T] ArenaTree::remove(self : ArenaTree[T], id : TreeId) -> T? {
  if !self.alive(id) {
    return None
  }
  let value = self.values[id.index]
  let doomed = self.preorder_below(id, true)
  self.unlink_node(id.index)
  for node in doomed {
    self.values[node.index] = None
    self.generations[node.index] = self.generations[node.index] + 1U
    self.parents[node.index] = -1
    self.first_child[node.index] = -1
    self.last_child[node.index] = -1
    self.previous[node.index] = -1
    self.next[node.index] = -1
    self.free.push(node.index)
    self.len = self.len - 1
  }
  value
}

///|
/// Cuts a subtree loose and returns it as a tree of its own. The copy owns its
/// nodes, so the ids of the returned tree are its own; the original keeps its
/// ids. The cost is the size of the subtree, because the nodes are rebuilt.
pub fn[T] ArenaTree::detach(self : ArenaTree[T], id : TreeId) -> ArenaTree[T]? {
  if !self.alive(id) {
    return None
  }
  let source : ArenaTree[T] = self.copy()
  let extracted : ArenaTree[T] = ArenaTree::new()
  let root_value = source.values[id.index].unwrap()
  let new_root : TreeId = extracted.add(root_value)
  let pairs : Array[(TreeId, TreeId)] = [(id, new_root)]
  let mut cursor = 0
  while cursor < pairs.length() {
    let (old_parent, new_parent) = pairs[cursor]
    cursor = cursor + 1
    for child in source.children(old_parent) {
      let value = source.values[child.index].unwrap()
      let created = extracted.add_child(new_parent, value)
      pairs.push((child, created))
    }
  }
  let _ = self.remove(id)
  Some(extracted)
}

///|
/// The number of nodes.
pub fn[T] ArenaTree::length(self : ArenaTree[T]) -> Int32 {
  self.len
}

///|
/// Whether the tree holds no node.
pub fn[T] ArenaTree::is_empty(self : ArenaTree[T]) -> Bool {
  self.len == 0
}

///|
/// Removes every node; the ids issued before it name nothing afterwards.
pub fn[T] ArenaTree::clear(self : ArenaTree[T]) -> Unit {
  self.values.clear()
  self.generations.clear()
  self.free.clear()
  self.parents.clear()
  self.first_child.clear()
  self.last_child.clear()
  self.previous.clear()
  self.next.clear()
  self.root = -1
  self.len = 0
}

///|
/// A copy that owns its arrays: an edit to either tree leaves the other alone, and an id names the same node in both.
pub fn[T] ArenaTree::copy(self : ArenaTree[T]) -> ArenaTree[T] {
  {
    values: self.values.copy(),
    generations: self.generations.copy(),
    free: self.free.copy(),
    parents: self.parents.copy(),
    first_child: self.first_child.copy(),
    last_child: self.last_child.copy(),
    previous: self.previous.copy(),
    next: self.next.copy(),
    root: self.root,
    len: self.len,
  }
}
