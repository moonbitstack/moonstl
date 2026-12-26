///|
test "egraph config resolves via moonknob" {
  let cfg : @egraph.EGraphConfig = {
    iter_limit: 24,
    node_limit: 8192,
    explanations: true,
  }
  let res = @egraph.EGraphConfig::resolve(config=cfg, iter_limit=32)
  @test.assert_eq(res.iter_limit, 32)
  @test.assert_eq(res.node_limit, 8192)
  @test.assert_eq(res.explanations, true)
}

///|
#derive(Eq, Hash)
priv enum ArithOp {
  Num(Int64)
  Sym(String)
  Add
  Mul
}

///|
test "analyzed egraph constant folding simplifies (x * 0) + y to y" {
  let make = fn(
    op : ArithOp,
    kids : ArrayView[@egraph.ConstData],
  ) -> @egraph.ConstData {
    match op {
      Num(v) => @egraph.ConstData::Known(v)
      Sym(_) => @egraph.ConstData::Unknown
      Add =>
        match (kids[0], kids[1]) {
          (Known(a), Known(b)) => Known(a + b)
          _ => Unknown
        }
      Mul =>
        match (kids[0], kids[1]) {
          (Known(0L), _) | (_, Known(0L)) => Known(0L)
          (Known(a), Known(b)) => Known(a * b)
          _ => Unknown
        }
    }
  }
  let modify = fn(
    eg : @egraph.AnalyzedEGraph[ArithOp, @egraph.ConstData],
    cid : @egraph.EClassId,
  ) -> Unit {
    match eg.data(cid) {
      Known(v) => {
        let c = eg.add(@egraph.ENode::leaf(Num(v)))
        let _ = eg.union(cid, c)
      }
      _ => ()
    }
  }
  let eg : @egraph.AnalyzedEGraph[ArithOp, @egraph.ConstData] = @egraph.AnalyzedEGraph::new(
    make~,
    modify~,
  )
  let x = eg.add(@egraph.ENode::leaf(Sym("x")))
  let y = eg.add(@egraph.ENode::leaf(Sym("y")))
  let zero = eg.add(@egraph.ENode::leaf(Num(0L)))
  let prod = eg.add(@egraph.ENode::new(Mul, [x, zero]))
  let sum = eg.add(@egraph.ENode::new(Add, [prod, y]))
  // Rewrite rule: 0 + ?v0 => ?v0
  let rules = [
    @egraph.Rewrite::new(
      "add_zero",
      @egraph.Pat::PApp(Add, [
        @egraph.Pat::PApp(Num(0L), []),
        @egraph.Pat::PVar(0),
      ]),
      @egraph.Pat::PVar(0),
    ),
  ]
  let saturated = eg.saturate(rules[:])
  assert_true(saturated)
  assert_true(eg.equiv(prod, zero))
  assert_true(eg.equiv(sum, y))
  @test.assert_eq(eg.data(prod), @egraph.ConstData::Known(0L))
}

///|
test "dag-aware extraction prefers shared subgraph over cheaper tree" {
  // Build root with two equivalent forms:
  // Form A: add(e1, e1) where e1 = heavy(x) (heavy=10, x=1, add=1) -> tree cost 23, DAG cost 12
  // Form B: alt(y, z) (alt=15, y=1, z=1) -> tree cost 17, DAG cost 17
  let eg : @egraph.EGraph[String] = @egraph.EGraph::new()
  let x = eg.add(@egraph.ENode::leaf("x"))
  let e1 = eg.add(@egraph.ENode::new("heavy", [x]))
  let form_a = eg.add(@egraph.ENode::new("add", [e1, e1]))
  let y = eg.add(@egraph.ENode::leaf("y"))
  let z = eg.add(@egraph.ENode::leaf("z"))
  let form_b = eg.add(@egraph.ENode::new("alt", [y, z]))
  let _ = eg.union(form_a, form_b)
  eg.rebuild()
  let op_cost = fn(op : String) -> Int64 {
    if op == "heavy" {
      10L
    } else if op == "alt" {
      15L
    } else {
      1L
    }
  }
  let (tree_cost, _) = eg.extract(form_a, (op, kids) => {
    let mut s = op_cost(op)
    for k in kids {
      s = s + k
    }
    s
  })
  @test.assert_eq(tree_cost, 17L)
  let (dag_cost, dag_expr) = eg.extract_dag(form_a, op_cost)
  @test.assert_eq(dag_cost, 12L)
  @test.assert_eq(dag_expr.length(), 3)
  // CostFn trait extraction works directly on String AST size.
  let (ast_size, _) = eg.extract_by_cost(form_a)
  @test.assert_eq(ast_size, 3L)
}

///|
test "egglog transitive closure, lattice merge, congruence and verified explanation" {
  let egg = @egraph.Egglog::new()
  egg.define_relation("edge", 2)
  egg.define_relation("path", 2)
  egg.define_function("dist", 2, merge=(a, b) => {
    match (a, b) {
      (@egraph.Value::Int(x), @egraph.Value::Int(y)) =>
        @egraph.Value::Int(if x < y { x } else { y })
      _ => a
    }
  })
  egg.define_function("f", 1)
  let a = egg.fresh()
  let b = egg.fresh()
  let c = egg.fresh()
  let d = egg.fresh()
  let fa = egg.app("f", [@egraph.Value::Id(a)][:])
  let fc = egg.app("f", [@egraph.Value::Id(c)][:])
  let _ = egg.insert_fact(
    "edge",
    [@egraph.Value::Id(a), @egraph.Value::Id(b)][:],
  )
  let _ = egg.insert_fact(
    "edge",
    [@egraph.Value::Id(b), @egraph.Value::Id(c)][:],
  )
  let _ = egg.insert_fact(
    "edge",
    [@egraph.Value::Id(c), @egraph.Value::Id(d)][:],
  )
  let _ = egg.set_func(
    "dist",
    [@egraph.Value::Id(a), @egraph.Value::Id(b)][:],
    @egraph.Value::Int(10L),
  )
  let _ = egg.set_func(
    "dist",
    [@egraph.Value::Id(a), @egraph.Value::Id(b)][:],
    @egraph.Value::Int(3L),
  )
  let v = fn(name : String) { @egraph.Term::Var(name) }
  let rules = [
    @egraph.DatalogRule::new(
      "edge_to_path",
      [@egraph.Atom::new("edge", [v("x"), v("y")])],
      [@egraph.Action::Insert("path", [v("x"), v("y")])],
    ),
    @egraph.DatalogRule::new(
      "path_trans",
      [
        @egraph.Atom::new("path", [v("x"), v("y")]),
        @egraph.Atom::new("edge", [v("y"), v("z")]),
      ],
      [@egraph.Action::Insert("path", [v("x"), v("z")])],
    ),
    // Unify edge endpoints when connected (demonstrating Datalog -> E-Graph union)
    @egraph.DatalogRule::new(
      "merge_edge",
      [@egraph.Atom::new("edge", [v("x"), v("y")])],
      [@egraph.Action::Union(v("x"), v("y"))],
    ),
  ]
  let done = egg.run(rules[:], iter_limit=16)
  assert_true(done)
  // Minimum lattice merge preserved 3 < 10.
  @test.assert_eq(
    egg.lookup("dist", [@egraph.Value::Id(a), @egraph.Value::Id(b)][:]),
    Some(@egraph.Value::Int(3L)),
  )
  // Congruence propagated f(a) == f(c).
  assert_true(egg.equiv(a, d))
  assert_true(egg.equiv(fa, fc))
  // Proof extraction yields verifiable shortest chain from a to d and fa to fc.
  let chain = egg.explain_equiv(a, d).unwrap()
  assert_true(chain.length() >= 1)
  assert_true(egg.verify_explanation(a, d, chain[:]))
  let fchain = egg.explain_equiv(fa, fc).unwrap()
  assert_true(egg.verify_explanation(fa, fc, fchain[:]))
}
