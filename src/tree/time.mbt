///|
/// Offline segment tree over time `[0, time_len)` for divide-and-conquer with rollbackable state.
pub struct TimeSegmentTree[E] {
  time_len : Int32
  nodes : Array[Array[E]]
}

///|
pub fn[E] TimeSegmentTree::new(
  time_len : Int32,
) -> TimeSegmentTree[E] raise @spec.Refused {
  if time_len <= 0 {
    raise @spec.Refused::Capacity(got=time_len)
  }
  { time_len, nodes: Array::makei(4 * time_len, _ => []), }
}

///|
pub fn[E] TimeSegmentTree::length(self : TimeSegmentTree[E]) -> Int32 {
  self.time_len
}

///|
fn[E] TimeSegmentTree::add_rec(
  self : TimeSegmentTree[E],
  idx : Int32,
  nl : Int32,
  nr : Int32,
  ql : Int32,
  qr : Int32,
  op : E,
) -> Unit {
  if ql >= nr || qr <= nl {
    return
  }
  if ql <= nl && nr <= qr {
    self.nodes[idx].push(op)
    return
  }
  let mid = (nl + nr) / 2
  self.add_rec(idx * 2, nl, mid, ql, qr, op)
  self.add_rec(idx * 2 + 1, mid, nr, ql, qr, op)
}

///|
/// Registers `op` as active on half-open time interval `[l, r)`.
pub fn[E] TimeSegmentTree::add(
  self : TimeSegmentTree[E],
  l : Int32,
  r : Int32,
  op : E,
) -> Unit {
  let cl = if l < 0 { 0 } else { l }
  let cr = if r > self.time_len { self.time_len } else { r }
  if cl < cr {
    self.add_rec(1, 0, self.time_len, cl, cr, op)
  }
}

///|
fn[E, S : Rollbackable] TimeSegmentTree::dfs(
  self : TimeSegmentTree[E],
  idx : Int32,
  nl : Int32,
  nr : Int32,
  state : S,
  apply : (S, E) -> Unit,
  query : (S, Int32) -> Unit,
) -> Unit {
  let snap = state.snapshot()
  for op in self.nodes[idx] {
    apply(state, op)
  }
  if nr - nl == 1 {
    query(state, nl)
  } else {
    let mid = (nl + nr) / 2
    self.dfs(idx * 2, nl, mid, state, apply, query)
    self.dfs(idx * 2 + 1, mid, nr, state, apply, query)
  }
  state.rollback(snap)
}

///|
/// Traverses the time tree in DFS order, applying/rolling back events and invoking `query(state, t)` at each leaf.
pub fn[E, S : Rollbackable] TimeSegmentTree::solve(
  self : TimeSegmentTree[E],
  state : S,
  apply : (S, E) -> Unit,
  query : (S, Int32) -> Unit,
) -> Unit {
  self.dfs(1, 0, self.time_len, state, apply, query)
}

///|
/// Answers offline dynamic connectivity queries `(t, u, v)` given edges `(u, v, l, r)` active on `[l, r)`.
pub fn offline_connectivity(
  n : Int32,
  edges : ArrayView[(Int32, Int32, Int32, Int32)],
  queries : ArrayView[(Int32, Int32, Int32)],
) -> Array[Bool] raise @spec.Refused {
  let mut max_t = 1
  for e in edges {
    if e.3 > max_t {
      max_t = e.3
    }
  }
  for q in queries {
    if q.0 + 1 > max_t {
      max_t = q.0 + 1
    }
  }
  let tree : TimeSegmentTree[(Int32, Int32)] = TimeSegmentTree::new(max_t)
  for e in edges {
    tree.add(e.2, e.3, (e.0, e.1))
  }
  let buckets : Array[Array[(Int32, Int32, Int32)]] = Array::makei(max_t, _ => {
    []
  })
  for i in 0..<queries.length() {
    let (t, u, v) = queries[i]
    if t >= 0 && t < max_t {
      buckets[t].push((i, u, v))
    }
  }
  let answers = Array::make(queries.length(), false)
  let dsu = RollbackDisjointSet::new(n)
  tree.solve(dsu, fn(s, edge) { ignore(s.union(edge.0, edge.1)) }, fn(s, t) {
    for q in buckets[t] {
      answers[q.0] = s.connected(q.1, q.2)
    }
  })
  answers
}
