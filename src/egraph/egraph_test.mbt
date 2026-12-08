///|
fn eval_cost(_op : String, children : ArrayView[Int64]) -> Int64 {
  let mut sum = 1L
  for c in children {
    sum = sum + c
  }
  sum
}

///|
test "egraph congruence closure propagates multi-level equalities" {
  let eg : @egraph.EGraph[String] = @egraph.EGraph::new()
  let a = eg.add(@egraph.ENode::leaf("a"))
  let b = eg.add(@egraph.ENode::leaf("b"))
  let fa = eg.add(@egraph.ENode::new("f", [a]))
  let fb = eg.add(@egraph.ENode::new("f", [b]))
  let ffa = eg.add(@egraph.ENode::new("f", [fa]))
  let ffb = eg.add(@egraph.ENode::new("f", [fb]))
  @test.assert_eq(eg.equiv(ffa, ffb), false)
  let _ = eg.union(a, b)
  eg.rebuild()
  @test.assert_eq(eg.equiv(fa, fb), true)
  @test.assert_eq(eg.equiv(ffa, ffb), true)
  @test.assert_eq(eg.class_count(), 3)
}

///|
test "egraph hash-consing shares identical expressions and rebuilds cycles" {
  let eg : @egraph.EGraph[String] = @egraph.EGraph::new()
  let expr : @egraph.RecExpr[String] = @egraph.RecExpr::new()
  let x = expr.add(@egraph.ENode::leaf("x"))
  let fx = expr.add(@egraph.ENode::new("f", [x]))
  let root1 = eg.add_expr(expr)
  let root2 = eg.add_expr(expr)
  @test.assert_eq(root1, root2)
  @test.assert_eq(expr.length(), 2)
  @test.assert_eq(expr.root() == Some(fx), true)

  // Merge x = f(x) to create a cycle in the e-class, then extract minimal leaf `x`.
  let x_id = eg.add(@egraph.ENode::leaf("x"))
  let _ = eg.union(x_id, root1)
  eg.rebuild()
  let (cost, extracted) = eg.extract(root1, eval_cost)
  @test.assert_eq(cost, 1L)
  @test.assert_eq(extracted.length(), 1)
  @test.assert_eq(extracted.nodes()[0].op, "x")
}

///|
test "egraph equality saturation optimizes (x * 2) / 2 to x" {
  let eg : @egraph.EGraph[String] = @egraph.EGraph::new()
  let x = eg.add(@egraph.ENode::leaf("x"))
  let one = eg.add(@egraph.ENode::leaf("1"))
  let two = eg.add(@egraph.ENode::leaf("2"))
  let mul = eg.add(@egraph.ENode::new("*", [x, two]))
  let expr = eg.add(@egraph.ENode::new("/", [mul, two]))

  let rules : Array[@egraph.Rewrite[String]] = [
    @egraph.Rewrite::new(
      "mul2-shl",
      PApp("*", [PVar(0), PApp("2", [])]),
      PApp("<<", [PVar(0), PApp("1", [])]),
    ),
    @egraph.Rewrite::new(
      "shl-div2",
      PApp("/", [PApp("<<", [PVar(0), PApp("1", [])]), PApp("2", [])]),
      PVar(0),
    ),
    @egraph.Rewrite::new(
      "mul-one",
      PApp("*", [PVar(0), PApp("1", [])]),
      PVar(0),
    ),
  ]
  ignore(one)
  let saturated = eg.saturate(rules[:])
  @test.assert_eq(saturated, true)
  @test.assert_eq(eg.equiv(expr, x), true)

  let (best_cost, best_expr) = eg.extract(expr, (op, children) => {
    let own = if op == "*" || op == "/" { 5L } else { 1L }
    let mut sum = own
    for c in children {
      sum = sum + c
    }
    sum
  })
  @test.assert_eq(best_cost, 1L)
  @test.assert_eq(best_expr.nodes()[best_expr.root().unwrap().id()].op, "x")

  let refused : Result[Bool, Int32] = Ok(eg.saturate(rules[:], iter_limit=0)) catch {
    @spec.Refused::Capacity(got~) => Err(got)
    _ => Err(-1)
  }
  @test.assert_eq(refused, Err(0))
}
