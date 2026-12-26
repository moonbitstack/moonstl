///| Core equivalence graph: hash-consed insertion, disjoint-set union, and
/// upward congruence-closure rebuilding.

///|
priv struct EClassData[Op] {
  nodes : Array[ENode[Op]]
  parents : Array[(ENode[Op], EClassId)]
}

///|
/// An equivalence graph supporting hash-consed insertion, congruence-closure
/// rebuilding, batched e-matching rewrites, and monotone cycle-safe extraction.
struct EGraph[Op] {
  dsu : @tree.DisjointSet
  hashcons : Map[ENode[Op], EClassId]
  class_data : @seq.Arena[EClassData[Op]]
  pending : Array[EClassId]
  dirty : Array[Int32]
}

///|
/// Creates an empty e-graph.
pub fn[Op : Eq + Hash] EGraph::new() -> EGraph[Op] {
  {
    dsu: @tree.DisjointSet::new(),
    hashcons: Map([]),
    class_data: @seq.Arena::new(),
    pending: [],
    dirty: [],
  }
}

///|
fn[Op] EGraph::canonicalize(self : EGraph[Op], node : ENode[Op]) -> ENode[Op] {
  node.map_children(c => self.find(c))
}

///|
/// Canonical e-class representative currently holding `id`.
pub fn[Op] EGraph::find(self : EGraph[Op], id : EClassId) -> EClassId {
  { value: self.dsu.find(id.value), }
}

///|
/// Whether `a` and `b` currently belong to the same equivalence class.
pub fn[Op] EGraph::equiv(self : EGraph[Op], a : EClassId, b : EClassId) -> Bool {
  self.dsu.connected(a.value, b.value)
}

///|
/// Interns `node` after canonicalizing its children, creating a new e-class
/// only when an equivalent canonical e-node is not yet present.
pub fn[Op : Eq + Hash] EGraph::add(
  self : EGraph[Op],
  node : ENode[Op],
) -> EClassId {
  let canon = self.canonicalize(node)
  match self.hashcons.get(canon) {
    Some(existing) => self.find(existing)
    None => {
      let raw = self.dsu.add()
      let cid : EClassId = { value: raw, }
      let arena_id = self.class_data.alloc({ nodes: [canon], parents: [], })
      if arena_id.index() != raw {
        abort("moonstl: egraph class arena out of sync with dsu")
      }
      self.hashcons.set(canon, cid)
      for ch in canon.children {
        let ch_data = self.class_data.at({ index: ch.value, })
        ch_data.parents.push((canon, cid))
      }
      cid
    }
  }
}

///|
/// Inserts every node of bottom-up `expr` and returns the root's e-class id.
pub fn[Op : Eq + Hash] EGraph::add_expr(
  self : EGraph[Op],
  expr : RecExpr[Op],
) -> EClassId {
  let mapped : Array[EClassId] = []
  for node in expr.items {
    let resolved = node.map_children(idx => mapped[idx.value])
    mapped.push(self.add(resolved))
  }
  mapped[mapped.length() - 1]
}

///|
/// Merges the equivalence classes containing `a` and `b`, scheduling upward
/// congruence closure on the next [`EGraph::rebuild`].
pub fn[Op] EGraph::union(
  self : EGraph[Op],
  a : EClassId,
  b : EClassId,
) -> EClassId {
  let ra = self.find(a)
  let rb = self.find(b)
  if ra == rb {
    return ra
  }
  let _ = self.dsu.union(ra.value, rb.value)
  let winner = self.find(ra)
  let loser = if winner == ra { rb } else { ra }
  let w_data = self.class_data.at({ index: winner.value, })
  let l_data = self.class_data.at({ index: loser.value, })
  while !l_data.nodes.is_empty() {
    match l_data.nodes.pop() {
      Some(n) => w_data.nodes.push(n)
      None => ()
    }
  }
  while !l_data.parents.is_empty() {
    match l_data.parents.pop() {
      Some(p) => w_data.parents.push(p)
      None => ()
    }
  }
  self.pending.push(winner)
  self.dirty.push(winner.value)
  winner
}

///|
fn[Op : Eq + Hash] EGraph::repair(self : EGraph[Op], raw_id : Int32) -> Unit {
  let rep = self.find({ value: raw_id, }).value
  let data = self.class_data.at({ index: rep, })
  let parents = data.parents.copy()
  data.parents.clear()
  for entry in parents {
    let (node, p_class) = entry
    self.hashcons.remove(node)
    let canon = self.canonicalize(node)
    let cur_p = self.find(p_class)
    match self.hashcons.get(canon) {
      Some(existing) => {
        let _ = self.union(cur_p, existing)
      }
      None => self.hashcons.set(canon, cur_p)
    }
  }
  let dedup_parents : Map[ENode[Op], EClassId] = Map([])
  for entry in parents {
    let (node, p_class) = entry
    let canon = self.canonicalize(node)
    match dedup_parents.get(canon) {
      Some(prev_class) => {
        let _ = self.union(p_class, prev_class)
      }
      None => ()
    }
    dedup_parents.set(canon, self.find(p_class))
  }
  let target = self.class_data.at({ index: self.find({ value: rep, }).value, })
  for canon, cid in dedup_parents {
    target.parents.push((canon, self.find(cid)))
  }
}

///|
/// Restores the congruence invariant after one or more [`EGraph::union`] calls
/// by propagating merges upward until a fixpoint is reached.
pub fn[Op : Eq + Hash] EGraph::rebuild(self : EGraph[Op]) -> Unit {
  while !self.pending.is_empty() {
    let seen_todo : Map[Int32, Unit] = Map([])
    let todo : Array[Int32] = []
    while !self.pending.is_empty() {
      match self.pending.pop() {
        Some(raw) => {
          let rep = self.find(raw).value
          if !seen_todo.contains(rep) {
            seen_todo.set(rep, ())
            todo.push(rep)
          }
        }
        None => ()
      }
    }
    for rep in todo {
      self.repair(rep)
    }
  }
  let cleaned : Map[Int32, Unit] = Map([])
  while !self.dirty.is_empty() {
    match self.dirty.pop() {
      Some(raw) => {
        let rep = self.find({ value: raw, }).value
        if cleaned.contains(rep) {
          continue
        }
        cleaned.set(rep, ())
        let data = self.class_data.at({ index: rep, })
        let uniq : Array[ENode[Op]] = []
        let seen_nodes : Map[ENode[Op], Unit] = Map([])
        for old_node in data.nodes {
          self.hashcons.remove(old_node)
          let canon = self.canonicalize(old_node)
          if !seen_nodes.contains(canon) {
            seen_nodes.set(canon, ())
            uniq.push(canon)
            self.hashcons.set(canon, { value: rep, })
          }
        }
        data.nodes.clear()
        for n in uniq {
          data.nodes.push(n)
        }
      }
      None => ()
    }
  }
}

///|
/// Number of distinct equivalence classes currently in the e-graph.
pub fn[Op] EGraph::class_count(self : EGraph[Op]) -> Int32 {
  self.dsu.set_count()
}

///|
/// Total number of canonical e-nodes across all equivalence classes.
pub fn[Op] EGraph::node_count(self : EGraph[Op]) -> Int32 {
  let n = self.dsu.length()
  let mut count = 0
  for i in 0..<n {
    if self.dsu.find(i) == i {
      count = count + self.class_data.at({ index: i, }).nodes.length()
    }
  }
  count
}

///|
/// Canonical e-nodes stored in the equivalence class of `id`.
pub fn[Op] EGraph::class_nodes(
  self : EGraph[Op],
  id : EClassId,
) -> Array[ENode[Op]] {
  let rep = self.find(id).value
  self.class_data.at({ index: rep, }).nodes.copy()
}

///|
/// Canonical e-class representatives currently present in the e-graph.
pub fn[Op] EGraph::classes(self : EGraph[Op]) -> Array[EClassId] {
  let out : Array[EClassId] = []
  let n = self.dsu.length()
  for i in 0..<n {
    if self.dsu.find(i) == i {
      out.push({ value: i, })
    }
  }
  out
}
