///|
/// Selects maximum-cardinality non-overlapping half-open intervals `[start, end)`, returning original indices.
pub fn interval_schedule(intervals : ArrayView[(Int32, Int32)]) -> Array[Int32] {
  let valid : Array[(Int32, Int32, Int32)] = []
  for i in 0..<intervals.length() {
    let (s, e) = intervals[i]
    if s <= e {
      valid.push((e, s, i))
    }
  }
  valid.sort_by(fn(a, b) {
    if a.0 != b.0 {
      a.0.compare(b.0)
    } else if a.1 != b.1 {
      a.1.compare(b.1)
    } else {
      a.2.compare(b.2)
    }
  })
  let chosen : Array[Int32] = []
  let mut last_end : Int32? = None
  for item in valid {
    let ok = match last_end {
      None => true
      Some(end) => item.1 >= end
    }
    if ok {
      chosen.push(item.2)
      last_end = Some(item.0)
    }
  }
  chosen
}

///|
/// Solves fractional knapsack for `(weight, value)` items under `capacity`, returning `(total_value, [(index, fraction)])`.
pub fn fractional_knapsack(
  items : ArrayView[(Double, Double)],
  capacity : Double,
) -> (Double, Array[(Int32, Double)]) {
  if capacity <= 0.0 || items.is_empty() {
    return (0.0, [])
  }
  let order : Array[(Int32, Double, Double, Double)] = []
  let mut total = 0.0
  let chosen : Array[(Int32, Double)] = []
  let mut rem = capacity
  for i in 0..<items.length() {
    let (w, v) = items[i]
    if v <= 0.0 {
      continue
    }
    if w <= 0.0 {
      total += v
      chosen.push((i, 1.0))
    } else {
      order.push((i, w, v, v / w))
    }
  }
  order.sort_by(fn(a, b) {
    let cmp = b.3.compare(a.3)
    if cmp != 0 {
      cmp
    } else {
      a.0.compare(b.0)
    }
  })
  for item in order {
    if rem <= 0.0 {
      break
    }
    let (idx, w, v, _) = item
    if w <= rem {
      total += v
      rem -= w
      chosen.push((idx, 1.0))
    } else {
      let frac = rem / w
      total += v * frac
      rem = 0.0
      chosen.push((idx, frac))
    }
  }
  (total, chosen)
}

///|
priv enum HuffNode {
  Leaf(Int32)
  Branch(HuffNode, HuffNode)
}

///|
fn assign_huff(node : HuffNode, prefix : String, out : Array[String]) -> Unit {
  match node {
    Leaf(idx) => out[idx] = if prefix == "" { "0" } else { prefix }
    Branch(l, r) => {
      assign_huff(l, prefix + "0", out)
      assign_huff(r, prefix + "1", out)
    }
  }
}

///|
/// Builds optimal prefix-free Huffman binary codes for `weights`.
pub fn huffman_codes(weights : ArrayView[Double]) -> Array[String] {
  let n = weights.length()
  if n == 0 {
    return []
  }
  let out = Array::make(n, "")
  if n == 1 {
    out[0] = "0"
    return out
  }
  let queue : Array[(Double, Int32, HuffNode)] = Array::makei(n, i => {
    (weights[i], i, Leaf(i))
  })
  let mut next_tie = n
  while queue.length() > 1 {
    queue.sort_by(fn(a, b) {
      let c = a.0.compare(b.0)
      if c != 0 {
        c
      } else {
        a.1.compare(b.1)
      }
    })
    let a = queue.remove(0)
    let b = queue.remove(0)
    queue.push((a.0 + b.0, next_tie, Branch(a.2, b.2)))
    next_tie += 1
  }
  assign_huff(queue[0].2, "", out)
  out
}
