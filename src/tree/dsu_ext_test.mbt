///|
test "WeightedDisjointSet tracks potentials and detects contradictions" {
  let dsu : @tree.WeightedDisjointSet[Int32] = @tree.WeightedDisjointSet::with_size(
    5,
  )
  assert_true(dsu.union(0, 1, 3))
  assert_true(dsu.union(1, 2, 4))
  assert_eq(dsu.diff(0, 2), Some(7))
  assert_eq(dsu.diff(2, 0), Some(-7))
  assert_false(dsu.union(0, 2, 8))
  assert_true(dsu.union(0, 2, 7))
  assert_eq(dsu.diff(0, 4), None)
  assert_eq(dsu.set_count(), 3)
}

///|
test "RollbackDisjointSet restores snapshots accurately" {
  let dsu = @tree.RollbackDisjointSet::new(5)
  assert_true(dsu.union(0, 1))
  let s1 = dsu.snapshot()
  assert_true(dsu.union(1, 2))
  assert_true(dsu.union(3, 4))
  assert_eq(dsu.set_count(), 2)
  assert_true(dsu.connected(0, 2))
  dsu.rollback(s1)
  assert_eq(dsu.set_count(), 4)
  assert_false(dsu.connected(0, 2))
  assert_true(dsu.connected(0, 1))
  assert_true(dsu.undo())
  assert_eq(dsu.set_count(), 5)
}

///|
test "KindDisjointSet handles 2-kind and 3-kind food chain relations" {
  let bip = @tree.KindDisjointSet::new(4)
  assert_true(bip.union_opposite(0, 1))
  assert_true(bip.union_opposite(1, 2))
  assert_true(bip.are_same(0, 2))
  assert_false(bip.union_opposite(0, 2))

  let chain = @tree.KindDisjointSet::new(4, kinds=3)
  assert_true(chain.union(0, 1, 1)) // 0 eats 1
  assert_true(chain.union(1, 2, 1)) // 1 eats 2
  assert_eq(chain.relate(0, 2), Some(2)) // 2 eats 0
  assert_false(chain.union(2, 0, 0)) // contradiction
  assert_true(chain.union(2, 0, 1)) // consistent
}

///|
fn brute_connected(
  n : Int32,
  edges : Array[(Int32, Int32, Int32, Int32)],
  t : Int32,
  u : Int32,
  v : Int32,
) -> Bool {
  if u == v {
    return true
  }
  let adj : Array[Array[Int32]] = Array::makei(n, _ => [])
  for e in edges {
    if e.2 <= t && t < e.3 {
      adj[e.0].push(e.1)
      adj[e.1].push(e.0)
    }
  }
  let vis = Array::make(n, false)
  let q : Array[Int32] = [u]
  vis[u] = true
  let mut head = 0
  while head < q.length() {
    let cur = q[head]
    head += 1
    if cur == v {
      return true
    }
    for nxt in adj[cur] {
      if !vis[nxt] {
        vis[nxt] = true
        q.push(nxt)
      }
    }
  }
  false
}

///|
test "TimeSegmentTree offline_connectivity matches BFS oracle at every timestamp" {
  let edges = [(0, 1, 0, 4), (1, 2, 2, 6), (2, 3, 1, 3), (0, 3, 4, 7)]
  let queries = [
    (0, 0, 1),
    (0, 0, 2),
    (2, 0, 3),
    (3, 0, 3),
    (4, 0, 3),
    (5, 1, 3),
    (6, 0, 2),
  ]
  let got = @tree.offline_connectivity(4, edges, queries)
  for i in 0..<queries.length() {
    let (t, u, v) = queries[i]
    assert_eq(got[i], brute_connected(4, edges, t, u, v))
  }
}
