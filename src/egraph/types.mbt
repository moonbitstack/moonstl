///| Core value types (`EClassId`, `ENode`, `RecExpr`, `Pat`, `Rewrite`) and
/// `@moonknob`-resolved saturation configuration (`EGraphConfig`).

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
/// Saturation budget and explanation configuration resolved through
/// `@moonknob.Merge`.
#derive(Eq, Debug)
pub(all) struct EGraphConfig {
  iter_limit : Int32
  node_limit : Int32
  explanations : Bool
}

///|
pub extend EGraphConfig with Eq::{equal, not_equal}

///|
pub extend EGraphConfig with Debug::{to_repr}

///|
/// Default saturation preset (`iter_limit = 16`, `node_limit = 4096`).
pub let egraph_config : EGraphConfig = {
  iter_limit: 16,
  node_limit: 4096,
  explanations: false,
}

///|
pub impl @moonknob.Mergeable for EGraphConfig with fn merge_into(
  self,
  extra,
  merge,
  prefix,
) {
  let k_iter = @moonknob.Merge::scoped_name(prefix, "iter_limit")
  let k_node = @moonknob.Merge::scoped_name(prefix, "node_limit")
  let k_exp = @moonknob.Merge::scoped_name(prefix, "explanations")
  {
    iter_limit: merge.pick(k_iter, self.iter_limit, Some(extra.iter_limit)),
    node_limit: merge.pick(k_node, self.node_limit, Some(extra.node_limit)),
    explanations: merge.pick(k_exp, self.explanations, Some(extra.explanations)),
  }
}

///|
/// Resolves `EGraphConfig` through `@moonknob.Merge` across
/// `Preset < Config < Flat`.
pub fn EGraphConfig::resolve(
  config? : EGraphConfig,
  iter_limit? : Int32,
  node_limit? : Int32,
  explanations? : Bool,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
) -> EGraphConfig {
  let base = match config {
    Some(cfg) => @spec.merge_options(egraph_config, cfg, wins~)
    None => egraph_config
  }
  let m = @moonknob.Merge::new(wins)
  {
    iter_limit: m.pick("iter_limit", base.iter_limit, iter_limit),
    node_limit: m.pick("node_limit", base.node_limit, node_limit),
    explanations: m.pick("explanations", base.explanations, explanations),
  }
}
