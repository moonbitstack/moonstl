///| E-matching pattern search, pattern instantiation, and equality saturation
/// loop for [`EGraph`].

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
/// Runs equality saturation using a `@moonknob`-resolved [`EGraphConfig`].
pub fn[Op : Eq + Hash] EGraph::saturate_with_config(
  self : EGraph[Op],
  rules : ArrayView[Rewrite[Op]],
  config : EGraphConfig,
) -> Bool raise @spec.Refused {
  self.saturate(
    rules,
    iter_limit=config.iter_limit,
    node_limit=config.node_limit,
  )
}
