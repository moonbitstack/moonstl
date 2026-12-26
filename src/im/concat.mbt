///|
fn[T] node_arity(node : RrbNode[T]) -> Int32 {
  match node {
    Leaf(items) => items.length()
    Branch(children, _) => children.length()
  }
}

///|
fn[T] rebalance_nodes(
  left_children : Array[RrbNode[T]],
  center : Array[RrbNode[T]],
  right_children : Array[RrbNode[T]],
  shift : Int32,
) -> Array[RrbNode[T]] {
  let all : Array[RrbNode[T]] = []
  for i in 0..<(left_children.length() - 1) {
    all.push(left_children[i])
  }
  for c in center {
    all.push(c)
  }
  for i in 1..<right_children.length() {
    all.push(right_children[i])
  }
  let mut total_slots = 0
  for n in all {
    total_slots = total_slots + node_arity(n)
  }
  let min_nodes = (total_slots + rrb_branch - 1) / rrb_branch
  if all.length() <= min_nodes + rrb_err_max {
    return all
  }
  if shift == rrb_bits {
    let packed : Array[RrbNode[T]] = []
    let mut buf : Array[T] = []
    for n in all {
      match n {
        Leaf(items) =>
          for x in items {
            buf.push(x)
            if buf.length() == rrb_branch {
              packed.push(Leaf(buf))
              buf = []
            }
          }
        _ => ()
      }
    }
    if !buf.is_empty() {
      packed.push(Leaf(buf))
    }
    packed
  } else {
    let packed : Array[RrbNode[T]] = []
    let mut buf : Array[RrbNode[T]] = []
    for n in all {
      match n {
        Branch(cs, _) =>
          for c in cs {
            buf.push(c)
            if buf.length() == rrb_branch {
              packed.push(make_branch(buf, shift - rrb_bits))
              buf = []
            }
          }
        _ => ()
      }
    }
    if !buf.is_empty() {
      packed.push(make_branch(buf, shift - rrb_bits))
    }
    packed
  }
}

///|
fn[T] split_chunks(
  nodes : Array[RrbNode[T]],
  shift : Int32,
) -> Array[RrbNode[T]] {
  let out : Array[RrbNode[T]] = []
  let mut i = 0
  while i < nodes.length() {
    let end = if i + rrb_branch < nodes.length() {
      i + rrb_branch
    } else {
      nodes.length()
    }
    let chunk : Array[RrbNode[T]] = Array(capacity=end - i)
    for j in i..<end {
      chunk.push(nodes[j])
    }
    out.push(make_branch(chunk, shift))
    i = end
  }
  out
}

///|
fn[T] concat_trees(
  left : RrbNode[T],
  lshift : Int32,
  right : RrbNode[T],
  rshift : Int32,
) -> Array[RrbNode[T]] {
  if lshift > rshift {
    match left {
      Branch(lc, _) => {
        let mid = concat_trees(
          lc[lc.length() - 1],
          lshift - rrb_bits,
          right,
          rshift,
        )
        let merged = rebalance_nodes(lc, mid, [right], lshift)
        split_chunks(merged, lshift)
      }
      Leaf(_) => [left]
    }
  } else if rshift > lshift {
    match right {
      Branch(rc, _) => {
        let mid = concat_trees(left, lshift, rc[0], rshift - rrb_bits)
        let merged = rebalance_nodes([left], mid, rc, rshift)
        split_chunks(merged, rshift)
      }
      Leaf(_) => [right]
    }
  } else if lshift == 0 {
    match (left, right) {
      (Leaf(a), Leaf(b)) =>
        if a.length() + b.length() <= rrb_branch {
          let merged = a.copy()
          for x in b {
            merged.push(x)
          }
          [Leaf(merged)]
        } else {
          [left, right]
        }
      _ => [left, right]
    }
  } else {
    match (left, right) {
      (Branch(lc, _), Branch(rc, _)) => {
        let mid = concat_trees(
          lc[lc.length() - 1],
          lshift - rrb_bits,
          rc[0],
          rshift - rrb_bits,
        )
        let merged = rebalance_nodes(lc, mid, rc, lshift)
        split_chunks(merged, lshift)
      }
      _ => [left, right]
    }
  }
}
