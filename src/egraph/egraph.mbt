///|
/// An equivalence class identifier inside an [`EGraph`] or [`RecExpr`].
#derive(Eq, Compare, Hash, Debug)
pub(all) struct EClassId {
  value : Int32
}

///|
pub extend EClassId with Eq::{equal, not_equal}

///|
pub extend EClassId with Compare::{compare, lt, le, gt, ge}

///|
pub extend EClassId with Hash::{hash, hash_combine}

///|
pub extend EClassId with Debug::{to_repr}

///|
pub impl Show for EClassId with fn output(self, logger) {
  logger.write_string("e\{self.value}")
}

///|
pub extend EClassId with Show::{to_string, output}

///|
/// Raw zero-based integer index of this equivalence class.
pub fn EClassId::id(self : EClassId) -> Int32 {
  self.value
}

///|
/// An e-node pairing an operator symbol `op` with its child e-class ids.
#derive(Eq, Hash, Debug)
pub(all) struct ENode[Op] {
  op : Op
  children : Array[EClassId]
}

///|
pub extend ENode with Eq::{equal, not_equal}

///|
pub extend ENode with Hash::{hash, hash_combine}

///|
pub extend ENode with Debug::{to_repr}

///|
pub impl[Op : Show] Show for ENode[Op] with fn output(self, logger) {
  if self.children.is_empty() {
    Show::output(self.op, logger)
  } else {
    logger.write_string("(")
    Show::output(self.op, logger)
    for child in self.children {
      logger.write_string(" ")
      Show::output(child, logger)
    }
    logger.write_string(")")
  }
}

///|
pub extend ENode with Show::{to_string, output}

///|
/// Constructs a zero-arity e-node for `op`.
pub fn[Op] ENode::leaf(op : Op) -> ENode[Op] {
  { op, children: [], }
}

///|
/// Constructs an e-node applying `op` to `children`.
pub fn[Op] ENode::new(op : Op, children : Array[EClassId]) -> ENode[Op] {
  { op, children: children.copy(), }
}

///|
/// Returns a copy of this e-node with each child mapped through `f`.
pub fn[Op] ENode::map_children(
  self : ENode[Op],
  f : (EClassId) -> EClassId,
) -> ENode[Op] {
  { op: self.op, children: self.children.map(f), }
}

///|
/// A flat bottom-up expression DAG stored in topological post-order; children
/// of each node use indices `<` the parent's own position.
#derive(Eq, Debug)
pub struct RecExpr[Op] {
  items : Array[ENode[Op]]
}

///|
/// An empty expression DAG.
pub fn[Op] RecExpr::new() -> RecExpr[Op] {
  { items: [], }
}

///|
/// Appends `node` in bottom-up order and returns its handle in this expression.
pub fn[Op] RecExpr::add(self : RecExpr[Op], node : ENode[Op]) -> EClassId {
  let index = self.items.length()
  self.items.push(node)
  { value: index, }
}

///|
/// All nodes stored in bottom-up topological order.
pub fn[Op] RecExpr::nodes(self : RecExpr[Op]) -> ArrayView[ENode[Op]] {
  self.items[:]
}

///|
/// The handle of the root node (the last node added), or `None` if empty.
pub fn[Op] RecExpr::root(self : RecExpr[Op]) -> EClassId? {
  if self.items.is_empty() {
    None
  } else {
    Some({ value: self.items.length() - 1, })
  }
}

///|
/// Number of nodes in this expression.
pub fn[Op] RecExpr::length(self : RecExpr[Op]) -> Int32 {
  self.items.length()
}

///|
pub extend RecExpr with Eq::{equal, not_equal}

///|
pub extend RecExpr with Debug::{to_repr}

///|
pub impl[Op : Show] Show for RecExpr[Op] with fn output(self, logger) {
  logger.write_string("RecExpr([")
  for i in 0..<self.items.length() {
    if i > 0 {
      logger.write_string(", ")
    }
    Show::output(self.items[i], logger)
  }
  logger.write_string("])")
}

///|
pub extend RecExpr with Show::{to_string, output}

///|
/// A pattern for e-matching and equality-saturation rewrites: either a pattern
/// variable `PVar(id)` or an operator application `PApp(op, args)`.
#derive(Eq, Debug)
pub(all) enum Pat[Op] {
  PVar(Int32)
  PApp(Op, Array[Pat[Op]])
}

///|
pub extend Pat with Eq::{equal, not_equal}

///|
pub extend Pat with Debug::{to_repr}

///|
pub impl[Op : Show] Show for Pat[Op] with fn output(self, logger) {
  match self {
    PVar(v) => logger.write_string("?v\{v}")
    PApp(op, args) =>
      if args.is_empty() {
        Show::output(op, logger)
      } else {
        logger.write_string("(")
        Show::output(op, logger)
        for arg in args {
          logger.write_string(" ")
          Show::output(arg, logger)
        }
        logger.write_string(")")
      }
  }
}

///|
pub extend Pat with Show::{to_string, output}

///|
/// A named conditional-free rewrite rule `lhs => rhs`.
#derive(Eq, Debug)
pub(all) struct Rewrite[Op] {
  name : String
  lhs : Pat[Op]
  rhs : Pat[Op]
}

///|
pub extend Rewrite with Eq::{equal, not_equal}

///|
pub extend Rewrite with Debug::{to_repr}

///|
pub impl[Op : Show] Show for Rewrite[Op] with fn output(self, logger) {
  logger.write_string("\{self.name}: ")
  Show::output(self.lhs, logger)
  logger.write_string(" => ")
  Show::output(self.rhs, logger)
}

///|
pub extend Rewrite with Show::{to_string, output}

///|
/// Creates a named rewrite rule `lhs => rhs`.
pub fn[Op] Rewrite::new(
  name : String,
  lhs : Pat[Op],
  rhs : Pat[Op],
) -> Rewrite[Op] {
  { name, lhs, rhs, }
}

///|
priv struct EClassData[Op] {
  nodes : Array[ENode[Op]]
  parents : Array[(ENode[Op], EClassId)]
}

///|
/// An equivalence graph supporting hash-consed insertion, congruence-closure
/// rebuilding, batched e-matching rewrites, and monotone cycle-safe extraction.
pub struct EGraph[Op] {
  priv dsu : @tree.DisjointSet
  priv hashcons : Map[ENode[Op], EClassId]
  priv class_data : @seq.Arena[EClassData[Op]]
  priv pending : Array[EClassId]
  priv dirty : Array[Int32]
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

///|
fn[Op : Eq] EGraph::ematch_in(
  self : EGraph[Op],
  pat : Pat[Op],
  cid : EClassId,
  subst : Map[Int32, EClassId],
) -> Array[Map[Int32, EClassId]] {
  let rep = self.find(cid)
  match pat {
    PVar(v) =>
      match subst.get(v) {
        Some(bound) => if bound == rep { [subst.copy()] } else { [] }
        None => {
          let next = subst.copy()
          next.set(v, rep)
          [next]
        }
      }
    PApp(op, subpats) => {
      let results : Array[Map[Int32, EClassId]] = []
      let nodes = self.class_data.at({ index: rep.value, }).nodes
      for node in nodes {
        if node.op == op && node.children.length() == subpats.length() {
          let mut states : Array[Map[Int32, EClassId]] = [subst.copy()]
          for i in 0..<subpats.length() {
            let next_states : Array[Map[Int32, EClassId]] = []
            for st in states {
              for m in self.ematch_in(subpats[i], node.children[i], st) {
                next_states.push(m)
              }
            }
            states = next_states
            if states.is_empty() {
              break
            }
          }
          for st in states {
            results.push(st)
          }
        }
      }
      results
    }
  }
}

///|
/// Finds all `(eclass, substitution)` matches of `pat` across all canonical
/// equivalence classes in the e-graph.
pub fn[Op : Eq] EGraph::ematch(
  self : EGraph[Op],
  pat : Pat[Op],
) -> Array[(EClassId, Map[Int32, EClassId])] {
  let out : Array[(EClassId, Map[Int32, EClassId])] = []
  for cid in self.classes() {
    for subst in self.ematch_in(pat, cid, Map([])) {
      out.push((cid, subst))
    }
  }
  out
}

///|
fn[Op : Eq + Hash] EGraph::instantiate(
  self : EGraph[Op],
  pat : Pat[Op],
  subst : Map[Int32, EClassId],
) -> EClassId {
  match pat {
    PVar(v) =>
      match subst.get(v) {
        Some(cid) => self.find(cid)
        None => abort("moonstl: unbound pattern variable ?v\{v} in rewrite rhs")
      }
    PApp(op, args) => {
      let children = args.map(arg => self.instantiate(arg, subst))
      self.add(ENode::new(op, children))
    }
  }
}

///|
/// Runs equality saturation over `rules`, returning `true` when fixpoint is
/// reached before hitting `iter_limit` iterations or `node_limit` e-nodes.
/// Refuses non-positive limits with `@spec.Refused::Capacity`.
pub fn[Op : Eq + Hash] EGraph::saturate(
  self : EGraph[Op],
  rules : ArrayView[Rewrite[Op]],
  iter_limit~ : Int32 = 16,
  node_limit~ : Int32 = 4096,
) -> Bool raise @spec.Refused {
  if iter_limit <= 0 {
    raise @spec.Refused::Capacity(got=iter_limit)
  }
  if node_limit <= 0 {
    raise @spec.Refused::Capacity(got=node_limit)
  }
  self.rebuild()
  for _ in 0..<iter_limit {
    let batch : Array[(EClassId, Pat[Op], Map[Int32, EClassId])] = []
    for rule in rules {
      for hit in self.ematch(rule.lhs) {
        batch.push((hit.0, rule.rhs, hit.1))
      }
    }
    let mut changed = false
    for item in batch {
      if self.node_count() > node_limit {
        self.rebuild()
        return false
      }
      let (lhs_cid, rhs_pat, subst) = item
      let rhs_cid = self.instantiate(rhs_pat, subst)
      if !self.equiv(lhs_cid, rhs_cid) {
        let _ = self.union(lhs_cid, rhs_cid)
        changed = true
      }
      if self.node_count() > node_limit {
        self.rebuild()
        return false
      }
    }
    self.rebuild()
    if !changed {
      return true
    }
  }
  false
}

///|
fn[Op] EGraph::build_extracted(
  self : EGraph[Op],
  cid : Int32,
  best : Array[(Int64, ENode[Op])?],
  built : Map[Int32, EClassId],
  out : RecExpr[Op],
) -> EClassId {
  let rep = self.dsu.find(cid)
  match built.get(rep) {
    Some(id) => id
    None =>
      match best[rep] {
        Some((_, node)) => {
          let new_children = node.children.map(ch => {
            self.build_extracted(ch.value, best, built, out)
          })
          let id = out.add({ op: node.op, children: new_children, })
          built.set(rep, id)
          id
        }
        None => abort("moonstl: e-class has no finite acyclic term to extract")
      }
  }
}

///|
/// Extracts a minimal-cost term for `root` under monotone `cost_fn`.
/// Cycles created by merges such as `x = f(x)` terminate cleanly without
/// infinite recursion.
pub fn[Op] EGraph::extract(
  self : EGraph[Op],
  root : EClassId,
  cost_fn : (Op, ArrayView[Int64]) -> Int64,
) -> (Int64, RecExpr[Op]) {
  let n = self.dsu.length()
  let best : Array[(Int64, ENode[Op])?] = Array::make(n, None)
  let mut rounds = 0
  let mut changed = true
  // Bounded by class count to prevent divergence on non-monotone custom cost functions.
  while changed && rounds <= n {
    changed = false
    rounds = rounds + 1
    for c in 0..<n {
      if self.dsu.find(c) != c {
        continue
      }
      for node in self.class_data.at({ index: c, }).nodes {
        let child_costs : Array[Int64] = []
        let mut ok = true
        for ch in node.children {
          let rc = self.dsu.find(ch.value)
          match best[rc] {
            Some((cost, _)) => child_costs.push(cost)
            None => {
              ok = false
              break
            }
          }
        }
        if ok {
          let cand = cost_fn(node.op, child_costs[:])
          match best[c] {
            None => {
              best[c] = Some((cand, node))
              changed = true
            }
            Some((cur, _)) =>
              if cand < cur {
                best[c] = Some((cand, node))
                changed = true
              }
          }
        }
      }
    }
  }
  let rep = self.dsu.find(root.value)
  match best[rep] {
    Some((cost, _)) => {
      let expr : RecExpr[Op] = RecExpr::new()
      let built : Map[Int32, EClassId] = Map([])
      let _ = self.build_extracted(rep, best, built, expr)
      (cost, expr)
    }
    None => abort("moonstl: root e-class contains only unresolved cycles")
  }
}
