///| O(1) sparse-table RMQ over the Kasai LCP array of [`SuffixArray`].

///|
fn build_rmq(lcp : Array[Int32]) -> Array[Array[Int32]] {
  let n = lcp.length()
  if n == 0 {
    return []
  }
  let table : Array[Array[Int32]] = [lcp.copy()]
  let mut step = 1
  while step * 2 <= n {
    let prev = table[table.length() - 1]
    let len = n - step * 2 + 1
    let row : Array[Int32] = Array(capacity=len)
    for i in 0..<len {
      let a = prev[i]
      let b = prev[i + step]
      row.push(if a < b { a } else { b })
    }
    table.push(row)
    step = step * 2
  }
  table
}

///|
fn floor_log2_int(n : Int32) -> Int32 {
  let mut k = 0
  let mut x = n
  while x > 1 {
    x = x >> 1
    k = k + 1
  }
  k
}

///|
/// Longest common prefix length of the suffixes starting at text offsets `i`
/// and `j`, answered in O(1) via sparse-table RMQ over the Kasai LCP array.
pub fn SuffixArray::lcp_query(
  self : SuffixArray,
  i : Int32,
  j : Int32,
) -> Int32 {
  let n = self.order.length()
  if i < 0 || j < 0 || i >= n || j >= n {
    return 0
  }
  if i == j {
    return n - i
  }
  let ri = self.ranks[i]
  let rj = self.ranks[j]
  let lo = if ri < rj { ri } else { rj }
  let hi = if ri < rj { rj } else { ri }
  let left = lo + 1
  let span = hi - left + 1
  let k = floor_log2_int(span)
  let row = self.rmq[k]
  let a = row[left]
  let b = row[hi - (1 << k) + 1]
  if a < b {
    a
  } else {
    b
  }
}
