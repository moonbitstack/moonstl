///| Value, Datalog query/action AST, and proof-producing equivalence forest for
/// [`Egglog`] (`ExplainStep`, shortest-chain `explain_equiv`, independent
/// `verify_explanation`).

///|
/// Typed value stored in [`Egglog`] relations and function tables.
#derive(Eq, Hash, Compare, Debug)
pub(all) enum Value {
  /// Equivalence-class handle.
  Id(EClassId)
  /// 64-bit signed integer literal or lattice value.
  Int(Int64)
  /// String symbol or literal.
  Str(String)
}

///|
pub extend Value with Eq::{equal, not_equal}

///|
pub extend Value with Hash::{hash, hash_combine}

///|
pub extend Value with Compare::{compare, lt, le, gt, ge}

///|
pub extend Value with Debug::{to_repr}

///|
/// A term appearing inside a [`DatalogRule`] body atom or action.
#derive(Eq, Debug)
pub(all) enum Term {
  Var(String)
  Lit(Value)
}

///|
pub extend Term with Eq::{equal, not_equal}

///|
pub extend Term with Debug::{to_repr}

///|
/// One relational pattern `relation(args...)` in a conjunctive Datalog rule
/// body. For a function table `f(x_1, ..., x_k) = out`, `args` has length
/// `k + 1` with the output value in the final position.
#derive(Eq, Debug)
pub(all) struct Atom {
  relation : String
  args : Array[Term]
}

///|
pub extend Atom with Eq::{equal, not_equal}

///|
pub extend Atom with Debug::{to_repr}

///|
/// Constructs a relational body atom `relation(args...)`.
pub fn Atom::new(relation : String, args : Array[Term]) -> Atom {
  { relation, args, }
}

///|
/// An action executed when a [`DatalogRule`] body matches.
#derive(Eq, Debug)
pub(all) enum Action {
  /// Inserts a fact tuple into a Datalog relation.
  Insert(String, Array[Term])
  /// Sets or lattice-merges `func(args...) = value`.
  Set(String, Array[Term], Term)
  /// Unifies two `Value::Id` e-classes with the rule's name as proof reason.
  Union(Term, Term)
  /// Binds `var_name` to the interned e-class of `func(args...)`.
  LetApp(String, String, Array[Term])
}

///|
pub extend Action with Eq::{equal, not_equal}

///|
pub extend Action with Debug::{to_repr}

///|
/// A named conjunctive Datalog / equality-saturation rule.
#derive(Eq, Debug)
pub(all) struct DatalogRule {
  name : String
  body : Array[Atom]
  actions : Array[Action]
}

///|
pub extend DatalogRule with Eq::{equal, not_equal}

///|
pub extend DatalogRule with Debug::{to_repr}

///|
/// Constructs a named Datalog / equality-saturation rule.
pub fn DatalogRule::new(
  name : String,
  body : Array[Atom],
  actions : Array[Action],
) -> DatalogRule {
  { name, body, actions, }
}

///|
/// One verified rewrite step in a proof chain returned by
/// [`Egglog::explain_equiv`].
#derive(Eq, Debug)
pub(all) struct ExplainStep {
  from : EClassId
  to : EClassId
  rule : String
}

///|
pub extend ExplainStep with Eq::{equal, not_equal}

///|
pub extend ExplainStep with Debug::{to_repr}

///|
priv struct ProofGraph {
  adj : Array[Array[(Int32, String)]]
}

///|
fn ProofGraph::new() -> ProofGraph {
  { adj: [], }
}

///|
fn ProofGraph::add_node(self : ProofGraph) -> Unit {
  self.adj.push([])
}

///|
fn ProofGraph::record_edge(
  self : ProofGraph,
  a : Int32,
  b : Int32,
  rule : String,
) -> Unit {
  if a == b {
    return
  }
  self.adj[a].push((b, rule))
  self.adj[b].push((a, rule))
}

///|
fn ProofGraph::has_edge(
  self : ProofGraph,
  a : Int32,
  b : Int32,
  rule : String,
) -> Bool {
  if a < 0 || a >= self.adj.length() {
    return false
  }
  for edge in self.adj[a] {
    if edge.0 == b && edge.1 == rule {
      return true
    }
  }
  false
}

///|
fn ProofGraph::shortest_path(
  self : ProofGraph,
  start : Int32,
  goal : Int32,
) -> Array[ExplainStep]? {
  let n = self.adj.length()
  if start < 0 || start >= n || goal < 0 || goal >= n {
    return None
  }
  if start == goal {
    return Some([])
  }
  let visited : Array[Bool] = Array::make(n, false)
  let parent_node : Array[Int32] = Array::make(n, -1)
  let parent_rule : Array[String] = Array::make(n, "")
  let queue : Array[Int32] = [start]
  visited[start] = true
  let mut head = 0
  let mut found = false
  while head < queue.length() {
    let cur = queue[head]
    head = head + 1
    if cur == goal {
      found = true
      break
    }
    for edge in self.adj[cur] {
      let next = edge.0
      if !visited[next] {
        visited[next] = true
        parent_node[next] = cur
        parent_rule[next] = edge.1
        queue.push(next)
      }
    }
  }
  if !found {
    return None
  }
  let rev : Array[ExplainStep] = []
  let mut cur = goal
  while cur != start {
    let prev = parent_node[cur]
    rev.push({
      from: { value: prev, },
      to: { value: cur, },
      rule: parent_rule[cur],
    })
    cur = prev
  }
  let out : Array[ExplainStep] = []
  let mut i = rev.length() - 1
  while i >= 0 {
    out.push(rev[i])
    i = i - 1
  }
  Some(out)
}
