///| E-class semi-lattice analysis (`Analysis`, `ConstData`, `AnalyzedEGraph`)
/// supporting `make` / `merge` / `modify` abstract interpretation hooks during
/// equality saturation (Willsey et al. `egg`, POPL 2021).

///|
/// Open semi-lattice domain trait attached to e-classes inside
/// [`AnalyzedEGraph`]. `merge(self, other)` computes the join and returns
/// `(joined, changed)` where `changed` is `true` when `joined != self`.
pub(open) trait Analysis: Eq {
  fn merge(Self, Self) -> (Self, Bool)
}

///|
/// Ready-to-use constant-folding lattice domain implementing [`Analysis`].
#derive(Eq, Debug)
pub(all) enum ConstData {
  Unknown
  Known(Int64)
  Conflict
}

///|
pub extend ConstData with Eq::{equal, not_equal}

///|
pub extend ConstData with Debug::{to_repr}

///|
pub impl Analysis for ConstData with fn merge(self, other) {
  match (self, other) {
    (Unknown, Known(v)) => (Known(v), true)
    (Unknown, Conflict) => (Conflict, true)
    (Known(a), Known(b)) =>
      if a == b {
        (self, false)
      } else {
        (Conflict, true)
      }
    (Known(_), Conflict) => (Conflict, true)
    _ => (self, false)
  }
}

///|
/// An e-graph augmented with per-eclass semi-lattice [`Analysis`] data,
/// bottom-up `make`, monotone `merge`, and fixpoint `modify` hooks.
struct AnalyzedEGraph[Op, D] {
  graph : EGraph[Op]
  make_fn : (Op, ArrayView[D]) -> D
  modify_fn : (AnalyzedEGraph[Op, D], EClassId) -> Unit
  class_meta : Array[D]
  to_modify : Array[EClassId]
}

///|
/// Creates an empty analyzed e-graph with `make` (computing initial e-class
/// data from an operator and its children's data) and optional `modify`
/// (invoked whenever an e-class is created or its data changes).
pub fn[Op : Eq + Hash, D] AnalyzedEGraph::new(
  make~ : (Op, ArrayView[D]) -> D,
  modify~ : (AnalyzedEGraph[Op, D], EClassId) -> Unit = (_, _) => (),
) -> AnalyzedEGraph[Op, D] {
  {
    graph: EGraph::new(),
    make_fn: make,
    modify_fn: modify,
    class_meta: [],
    to_modify: [],
  }
}

///|
/// Underlying plain [`EGraph`].
pub fn[Op, D] AnalyzedEGraph::egraph(
  self : AnalyzedEGraph[Op, D],
) -> EGraph[Op] {
  self.graph
}

///|
/// Canonical representative of `id`.
pub fn[Op, D] AnalyzedEGraph::find(
  self : AnalyzedEGraph[Op, D],
  id : EClassId,
) -> EClassId {
  self.graph.find(id)
}

///|
/// Whether `a` and `b` are equivalent.
pub fn[Op, D] AnalyzedEGraph::equiv(
  self : AnalyzedEGraph[Op, D],
  a : EClassId,
  b : EClassId,
) -> Bool {
  self.graph.equiv(a, b)
}

///|
/// Current analysis datum stored on the canonical class of `id`.
pub fn[Op, D] AnalyzedEGraph::data(
  self : AnalyzedEGraph[Op, D],
  id : EClassId,
) -> D {
  self.class_meta[self.find(id).value]
}

///|
fn[Op, D] AnalyzedEGraph::eval_node(
  self : AnalyzedEGraph[Op, D],
  node : ENode[Op],
) -> D {
  let child_data : Array[D] = Array(capacity=node.children.length())
  for ch in node.children {
    child_data.push(self.class_meta[self.find(ch).value])
  }
  (self.make_fn)(node.op, child_data[:])
}

///|
/// Interns `node`, computing its initial analysis datum and triggering `modify`
/// when a new e-class is created.
pub fn[Op : Eq + Hash, D : Analysis] AnalyzedEGraph::add(
  self : AnalyzedEGraph[Op, D],
  node : ENode[Op],
) -> EClassId {
  let before = self.graph.dsu.length()
  let cid = self.graph.add(node)
  let after = self.graph.dsu.length()
  if after > before {
    let d = self.eval_node(node)
    self.class_meta.push(d)
    (self.modify_fn)(self, cid)
    cid
  } else {
    let rep = self.find(cid)
    let d = self.eval_node(node)
    let (joined, changed) = Analysis::merge(self.class_meta[rep.value], d)
    if changed {
      self.class_meta[rep.value] = joined
      self.to_modify.push(rep)
    }
    rep
  }
}

///|
/// Inserts every node of `expr` bottom-up and returns its root e-class id.
pub fn[Op : Eq + Hash, D : Analysis] AnalyzedEGraph::add_expr(
  self : AnalyzedEGraph[Op, D],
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
/// Merges `a` and `b`, joining their analysis data via `Analysis::merge` and
/// scheduling `modify` whenever the joined datum advances.
pub fn[Op, D : Analysis] AnalyzedEGraph::union(
  self : AnalyzedEGraph[Op, D],
  a : EClassId,
  b : EClassId,
) -> EClassId {
  let ra = self.find(a)
  let rb = self.find(b)
  if ra == rb {
    return ra
  }
  let da = self.class_meta[ra.value]
  let db = self.class_meta[rb.value]
  let winner = self.graph.union(ra, rb)
  let (joined, changed_a) = Analysis::merge(da, db)
  let (_, changed_b) = Analysis::merge(db, da)
  self.class_meta[winner.value] = joined
  if changed_a || changed_b {
    self.to_modify.push(winner)
  }
  winner
}

///|
/// Restores congruence closure and propagates analysis `make`/`merge`/`modify`
/// updates upward until fixpoint.
pub fn[Op : Eq + Hash, D : Analysis] AnalyzedEGraph::rebuild(
  self : AnalyzedEGraph[Op, D],
) -> Unit {
  let mut progress = true
  while progress {
    progress = false
    self.graph.rebuild()
    // Re-evaluate all canonical nodes and merge into their class datum.
    for cid in self.graph.classes() {
      let mut cur = self.class_meta[cid.value]
      let mut class_changed = false
      for node in self.graph.class_nodes(cid) {
        let cand = self.eval_node(node)
        let (joined, ch) = Analysis::merge(cur, cand)
        if ch {
          cur = joined
          class_changed = true
        }
      }
      if class_changed {
        self.class_meta[cid.value] = cur
        self.to_modify.push(cid)
        progress = true
      }
    }
    if !self.to_modify.is_empty() {
      let batch = self.to_modify.copy()
      self.to_modify.clear()
      let seen : Map[Int32, Unit] = Map([])
      for raw in batch {
        let rep = self.find(raw)
        if !seen.contains(rep.value) {
          seen.set(rep.value, ())
          let classes_before = self.graph.class_count()
          let nodes_before = self.graph.node_count()
          (self.modify_fn)(self, rep)
          if self.graph.class_count() != classes_before ||
            self.graph.node_count() != nodes_before ||
            !self.graph.pending.is_empty() {
            progress = true
          }
        }
      }
    }
  }
}

///|
/// Runs equality saturation with full `Analysis` propagation under `config`.
pub fn[Op : Eq + Hash, D : Analysis] AnalyzedEGraph::saturate(
  self : AnalyzedEGraph[Op, D],
  rules : ArrayView[Rewrite[Op]],
  config~ : EGraphConfig = egraph_config,
) -> Bool raise @spec.Refused {
  if config.iter_limit <= 0 {
    raise @spec.Refused::Capacity(got=config.iter_limit)
  }
  if config.node_limit <= 0 {
    raise @spec.Refused::Capacity(got=config.node_limit)
  }
  self.rebuild()
  for _ in 0..<config.iter_limit {
    let batch : Array[(EClassId, Pat[Op], Map[Int32, EClassId])] = []
    for rule in rules {
      for hit in self.graph.ematch(rule.lhs) {
        batch.push((hit.0, rule.rhs, hit.1))
      }
    }
    let mut changed = false
    for item in batch {
      if self.graph.node_count() > config.node_limit {
        self.rebuild()
        return false
      }
      let (lhs_cid, rhs_pat, subst) = item
      let rhs_cid = self.instantiate(rhs_pat, subst)
      if !self.equiv(lhs_cid, rhs_cid) {
        let _ = self.union(lhs_cid, rhs_cid)
        changed = true
      }
      if self.graph.node_count() > config.node_limit {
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
fn[Op : Eq + Hash, D : Analysis] AnalyzedEGraph::instantiate(
  self : AnalyzedEGraph[Op, D],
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
/// Extracts a minimal-cost term for `root` from the underlying e-graph.
pub fn[Op, D] AnalyzedEGraph::extract(
  self : AnalyzedEGraph[Op, D],
  root : EClassId,
  cost_fn : (Op, ArrayView[Int64]) -> Int64,
) -> (Int64, RecExpr[Op]) {
  self.graph.extract(root, cost_fn)
}
