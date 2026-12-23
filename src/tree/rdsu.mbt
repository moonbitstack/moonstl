///|
/// A state container that can record checkpoints and roll back mutations.
pub(open) trait Rollbackable {
  fn snapshot(Self) -> Int32
  fn rollback(Self, Int32) -> Unit
}

///|
struct RollbackEntry {
  child : Int32
  parent : Int32
  old_parent_size : Int32
}

///|
/// Union-find with union-by-size (no path compression) supporting O(1) snapshots and rollbacks.
pub struct RollbackDisjointSet {
  parents : Array[Int32]
  sizes : Array[Int32]
  history : Array[RollbackEntry]
  mut sets : Int32
}

///|
pub fn RollbackDisjointSet::new(
  n : Int32,
) -> RollbackDisjointSet raise @spec.Refused {
  if n < 0 {
    raise @spec.Refused::Capacity(got=n)
  }
  {
    parents: Array::makei(n, i => i),
    sizes: Array::make(n, 1),
    history: [],
    sets: n,
  }
}

///|
pub fn RollbackDisjointSet::length(self : RollbackDisjointSet) -> Int32 {
  self.parents.length()
}

///|
pub fn RollbackDisjointSet::is_empty(self : RollbackDisjointSet) -> Bool {
  self.parents.length() == 0
}

///|
pub fn RollbackDisjointSet::set_count(self : RollbackDisjointSet) -> Int32 {
  self.sets
}

///|
pub fn RollbackDisjointSet::find(
  self : RollbackDisjointSet,
  x : Int32,
) -> Int32 {
  let mut cur = x
  while self.parents[cur] != cur {
    cur = self.parents[cur]
  }
  cur
}

///|
pub fn RollbackDisjointSet::union(
  self : RollbackDisjointSet,
  x : Int32,
  y : Int32,
) -> Bool {
  let mut rx = self.find(x)
  let mut ry = self.find(y)
  if rx == ry {
    return false
  }
  if self.sizes[rx] < self.sizes[ry] {
    let tmp = rx
    rx = ry
    ry = tmp
  }
  self.history.push({ child: ry, parent: rx, old_parent_size: self.sizes[rx], })
  self.parents[ry] = rx
  self.sizes[rx] += self.sizes[ry]
  self.sets -= 1
  true
}

///|
pub fn RollbackDisjointSet::connected(
  self : RollbackDisjointSet,
  x : Int32,
  y : Int32,
) -> Bool {
  self.find(x) == self.find(y)
}

///|
pub fn RollbackDisjointSet::component_size(
  self : RollbackDisjointSet,
  x : Int32,
) -> Int32 {
  self.sizes[self.find(x)]
}

///|
pub fn RollbackDisjointSet::snapshot(self : RollbackDisjointSet) -> Int32 {
  self.history.length()
}

///|
pub fn RollbackDisjointSet::rollback(
  self : RollbackDisjointSet,
  snap : Int32,
) -> Unit {
  let target = if snap < 0 { 0 } else { snap }
  while self.history.length() > target {
    match self.history.pop() {
      Some(e) => {
        self.parents[e.child] = e.child
        self.sizes[e.parent] = e.old_parent_size
        self.sets += 1
      }
      None => break
    }
  }
}

///|
pub fn RollbackDisjointSet::undo(self : RollbackDisjointSet) -> Bool {
  if self.history.is_empty() {
    return false
  }
  self.rollback(self.history.length() - 1)
  true
}

///|
pub impl Rollbackable for RollbackDisjointSet with fn snapshot(self) {
  self.snapshot()
}

///|
pub impl Rollbackable for RollbackDisjointSet with fn rollback(self, snap) {
  self.rollback(snap)
}
