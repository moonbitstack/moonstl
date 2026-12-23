///|
/// Static O(n log n) build, O(1) idempotent range query table (RMQ, GCD, bitwise OR/AND).
pub struct SparseTable[T] {
  len : Int32
  op : (T, T) -> T
  logs : Array[Int32]
  table : Array[Array[T]]
}

///|
pub fn[T] SparseTable::from_array(
  data : ArrayView[T],
  op~ : (T, T) -> T,
) -> SparseTable[T] {
  let n = data.length()
  if n == 0 {
    return { len: 0, op, logs: [0], table: [], }
  }
  let logs = Array::make(n + 1, 0)
  for i in 2..<=n {
    logs[i] = logs[i / 2] + 1
  }
  let levels = logs[n] + 1
  let table : Array[Array[T]] = []
  table.push(Array::makei(n, i => data[i]))
  for k in 1..<levels {
    let half = 1 << (k - 1)
    let span = 1 << k
    let prev = table[k - 1]
    let row : Array[T] = Array::makei(n - span + 1, i => {
      op(prev[i], prev[i + half])
    })
    table.push(row)
  }
  { len: n, op, logs, table, }
}

///|
pub fn[T] SparseTable::length(self : SparseTable[T]) -> Int32 {
  self.len
}

///|
pub fn[T] SparseTable::is_empty(self : SparseTable[T]) -> Bool {
  self.len == 0
}

///|
/// Queries half-open range `[l, r)` in O(1). Returns `None` if invalid or empty.
pub fn[T] SparseTable::query(self : SparseTable[T], l : Int32, r : Int32) -> T? {
  if l < 0 || r > self.len || l >= r {
    return None
  }
  let k = self.logs[r - l]
  let span = 1 << k
  Some((self.op)(self.table[k][l], self.table[k][r - span]))
}
