///|
/// Maximum contiguous subarray sum (Kadane's algorithm) with `(sum, start, end_exclusive)`.
pub fn max_subarray(values : ArrayView[Double]) -> (Double, Int32, Int32)? {
  if values.is_empty() {
    return None
  }
  let mut best_sum = values[0]
  let mut best_l = 0
  let mut best_r = 1
  let mut cur_sum = values[0]
  let mut cur_l = 0
  for i in 1..<values.length() {
    let x = values[i]
    if cur_sum + x < x {
      cur_sum = x
      cur_l = i
    } else {
      cur_sum += x
    }
    if cur_sum > best_sum {
      best_sum = cur_sum
      best_l = cur_l
      best_r = i + 1
    }
  }
  Some((best_sum, best_l, best_r))
}

///|
/// O(n log n) Longest Increasing Subsequence indices (`strict = true` for `<`, `false` for `<=`).
pub fn[T : Compare] lis(
  values : ArrayView[T],
  strict~ : Bool = true,
) -> Array[Int32] {
  let n = values.length()
  if n == 0 {
    return []
  }
  let tails : Array[Int32] = []
  let prev = Array::make(n, -1)
  for i in 0..<n {
    let x = values[i]
    let mut lo = 0
    let mut hi = tails.length()
    while lo < hi {
      let mid = (lo + hi) / 2
      let c = values[tails[mid]].compare(x)
      let advance = if strict { c < 0 } else { c <= 0 }
      if advance {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    if lo > 0 {
      prev[i] = tails[lo - 1]
    }
    if lo == tails.length() {
      tails.push(i)
    } else {
      tails[lo] = i
    }
  }
  let res : Array[Int32] = []
  let mut cur = tails[tails.length() - 1]
  while cur != -1 {
    res.push(cur)
    cur = prev[cur]
  }
  res.rev_in_place()
  res
}

///|
/// Longest Common Subsequence of `a` and `b`.
pub fn[T : Eq] lcs(a : ArrayView[T], b : ArrayView[T]) -> Array[T] {
  let n = a.length()
  let m = b.length()
  let dp : Array[Array[Int32]] = Array::makei(n + 1, _ => Array::make(m + 1, 0))
  for i in 1..<=n {
    for j in 1..<=m {
      dp[i][j] = if a[i - 1] == b[j - 1] {
        dp[i - 1][j - 1] + 1
      } else if dp[i - 1][j] >= dp[i][j - 1] {
        dp[i - 1][j]
      } else {
        dp[i][j - 1]
      }
    }
  }
  let out : Array[T] = []
  let mut i = n
  let mut j = m
  while i > 0 && j > 0 {
    if a[i - 1] == b[j - 1] {
      out.push(a[i - 1])
      i -= 1
      j -= 1
    } else if dp[i - 1][j] >= dp[i][j - 1] {
      i -= 1
    } else {
      j -= 1
    }
  }
  out.rev_in_place()
  out
}

///|
/// 0/1 Knapsack for integer `(weight, value)` items under `capacity`, returning `(max_value, chosen_indices)`.
pub fn knapsack_01(
  items : ArrayView[(Int32, Double)],
  capacity : Int32,
) -> (Double, Array[Int32]) {
  if capacity <= 0 || items.is_empty() {
    return (0.0, [])
  }
  let n = items.length()
  let dp : Array[Array[Double]] = Array::makei(n + 1, _ => {
    Array::make(capacity + 1, 0.0)
  })
  for i in 1..<=n {
    let (w, v) = items[i - 1]
    for c in 0..<=capacity {
      let mut best = dp[i - 1][c]
      if w >= 0 && w <= c {
        let cand = dp[i - 1][c - w] + v
        if cand > best {
          best = cand
        }
      }
      dp[i][c] = best
    }
  }
  let chosen : Array[Int32] = []
  let mut c = capacity
  for i = n; i >= 1; i = i - 1 {
    if dp[i][c] > dp[i - 1][c] {
      chosen.push(i - 1)
      c -= items[i - 1].0
    }
  }
  chosen.rev_in_place()
  (dp[n][capacity], chosen)
}

///|
/// Unbounded knapsack for integer `(weight, value)` items under `capacity`, returning max value.
pub fn knapsack_unbounded(
  items : ArrayView[(Int32, Double)],
  capacity : Int32,
) -> Double {
  if capacity <= 0 || items.is_empty() {
    return 0.0
  }
  let dp = Array::make(capacity + 1, 0.0)
  for c in 1..<=capacity {
    let mut best = dp[c - 1]
    for item in items {
      let (w, v) = item
      if w > 0 && w <= c {
        let cand = dp[c - w] + v
        if cand > best {
          best = cand
        }
      }
    }
    dp[c] = best
  }
  dp[capacity]
}

///|
/// Minimum coins needed to make `amount` (or `None` if impossible).
pub fn coin_change(coins : ArrayView[Int32], amount : Int32) -> Int32? {
  if amount < 0 {
    return None
  }
  if amount == 0 {
    return Some(0)
  }
  let inf = amount + 1
  let dp = Array::make(amount + 1, inf)
  dp[0] = 0
  for c in coins {
    if c <= 0 || c > amount {
      continue
    }
    for a in c..<=amount {
      if dp[a - c] + 1 < dp[a] {
        dp[a] = dp[a - c] + 1
      }
    }
  }
  if dp[amount] >= inf {
    None
  } else {
    Some(dp[amount])
  }
}

///|
/// Returns query indices ordered by Mo's algorithm (Hilbert-free serpentine block order) for half-open `[l, r)`.
pub fn mo_order(queries : ArrayView[(Int32, Int32)], n : Int32) -> Array[Int32] {
  let q = queries.length()
  if q == 0 {
    return []
  }
  let mut block = 1
  while block * block < n {
    block += 1
  }
  let order = Array::makei(q, i => i)
  order.sort_by(fn(i, j) {
    let bi = queries[i].0 / block
    let bj = queries[j].0 / block
    if bi != bj {
      bi.compare(bj)
    } else if bi % 2 == 0 {
      queries[i].1.compare(queries[j].1)
    } else {
      queries[j].1.compare(queries[i].1)
    }
  })
  order
}

///|
/// Generic Mo's algorithm offline range query driver over half-open intervals `[l, r)`.
pub fn[R] mo_solve(
  n : Int32,
  queries : ArrayView[(Int32, Int32)],
  add_idx : (Int32) -> Unit,
  remove_idx : (Int32) -> Unit,
  answer : () -> R,
) -> Array[R?] {
  let q = queries.length()
  let out : Array[R?] = Array::make(q, None)
  let order = mo_order(queries, n)
  let mut cur_l = 0
  let mut cur_r = 0
  for idx in order {
    let (ql, qr) = queries[idx]
    if ql < 0 || qr > n || ql > qr {
      continue
    }
    while cur_l > ql {
      cur_l -= 1
      add_idx(cur_l)
    }
    while cur_r < qr {
      add_idx(cur_r)
      cur_r += 1
    }
    while cur_l < ql {
      remove_idx(cur_l)
      cur_l += 1
    }
    while cur_r > qr {
      cur_r -= 1
      remove_idx(cur_r)
    }
    out[idx] = Some(answer())
  }
  out
}
