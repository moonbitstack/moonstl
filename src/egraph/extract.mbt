///| Cost models (`CostFn`), monotone cycle-safe tree extraction, and DAG-aware
/// shared-subgraph extraction (`extract_dag`) for [`EGraph`].

///|
/// Open cost-function trait for AST operator extraction.
pub(open) trait CostFn {
  /// Returns the tree cost of `self` given its children's extracted costs.
  fn cost(Self, ArrayView[Int64]) -> Int64
  /// Returns the intrinsic single-node cost of `self` for DAG-aware extraction.
  fn node_cost(Self) -> Int64 = _
}

///|
impl CostFn with fn node_cost(self) {
  self.cost([])
}

///|
pub impl CostFn for String with fn cost(_self, children) {
  let mut total = 1L
  for c in children {
    total = total + c
  }
  total
}

///|
pub impl CostFn for Int32 with fn cost(_self, children) {
  let mut total = 1L
  for c in children {
    total = total + c
  }
  total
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

///|
/// Extracts a minimal-cost term for `root` using the operator's [`CostFn`]
/// implementation.
pub fn[Op : CostFn] EGraph::extract_by_cost(
  self : EGraph[Op],
  root : EClassId,
) -> (Int64, RecExpr[Op]) {
  self.extract(root, (op, children) => CostFn::cost(op, children))
}

///|
priv struct DagChoice[Op] {
  chosen : Map[Int32, ENode[Op]]
  total_cost : Int64
}

///|
fn[Op] build_dag_expr(
  dsu : @tree.DisjointSet,
  cid : Int32,
  chosen : Map[Int32, ENode[Op]],
  built : Map[Int32, EClassId],
  out : RecExpr[Op],
) -> EClassId {
  let rep = dsu.find(cid)
  match built.get(rep) {
    Some(id) => id
    None =>
      match chosen.get(rep) {
        Some(node) => {
          let kids = node.children.map(ch => {
            build_dag_expr(dsu, ch.value, chosen, built, out)
          })
          let id = out.add({ op: node.op, children: kids, })
          built.set(rep, id)
          id
        }
        None => abort("moonstl: missing dag choice during extraction")
      }
  }
}

///|
/// Extracts a minimal shared-DAG cost expression for `root`, charging
/// `op_cost(op)` **once** per unique e-class in the extracted DAG rather than
/// double-counting shared subexpressions.
pub fn[Op] EGraph::extract_dag(
  self : EGraph[Op],
  root : EClassId,
  op_cost : (Op) -> Int64,
) -> (Int64, RecExpr[Op]) {
  let n = self.dsu.length()
  let best : Array[DagChoice[Op]?] = Array::make(n, None)
  let mut rounds = 0
  let mut changed = true
  while changed && rounds <= n {
    changed = false
    rounds = rounds + 1
    for c in 0..<n {
      if self.dsu.find(c) != c {
        continue
      }
      for node in self.class_data.at({ index: c, }).nodes {
        let mut ok = true
        let merged : Map[Int32, ENode[Op]] = Map([])
        for ch in node.children {
          let rc = self.dsu.find(ch.value)
          if rc == c {
            ok = false
            break
          }
          match best[rc] {
            None => {
              ok = false
              break
            }
            Some(dc) => {
              if dc.chosen.contains(c) {
                ok = false
                break
              }
              for k, v in dc.chosen {
                if !merged.contains(k) {
                  merged.set(k, v)
                }
              }
            }
          }
        }
        if !ok {
          continue
        }
        merged.set(c, node)
        let mut cost = 0L
        for _, en in merged {
          cost = cost + op_cost(en.op)
        }
        let better = match best[c] {
          None => true
          Some(cur) => cost < cur.total_cost
        }
        if better {
          best[c] = Some({ chosen: merged, total_cost: cost, })
          changed = true
        }
      }
    }
  }
  let rep = self.dsu.find(root.value)
  match best[rep] {
    Some(dc) => {
      let expr : RecExpr[Op] = RecExpr::new()
      let built : Map[Int32, EClassId] = Map([])
      let _ = build_dag_expr(self.dsu, rep, dc.chosen, built, expr)
      (dc.total_cost, expr)
    }
    None => abort("moonstl: root e-class contains only unresolved cycles")
  }
}

///|
/// Extracts a minimal shared-DAG expression using [`CostFn::node_cost`].
pub fn[Op : CostFn] EGraph::extract_dag_by_cost(
  self : EGraph[Op],
  root : EClassId,
) -> (Int64, RecExpr[Op]) {
  self.extract_dag(root, op => CostFn::node_cost(op))
}
