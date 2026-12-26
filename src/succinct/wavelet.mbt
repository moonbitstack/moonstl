///|
/// Claude-Navarro Wavelet Matrix over a sequence of non-negative integers in
/// `[0, sigma)`.
///
/// Supports O(log sigma) random access (`at`), `rank`, `select`, range
/// `k`-th smallest (`range_kth`), 2D orthogonal range frequency counting
/// (`range_freq`), and range predecessor/successor queries.
#derive(Eq, Debug)
struct WaveletMatrix {
  len : Int32
  sigma : Int32
  levels : Int32
  layers : Array[RsBitVec]
  zeros : Array[Int32]
}

///|
pub extend WaveletMatrix with Eq::{equal, not_equal}

///|
pub extend WaveletMatrix with Debug::{to_repr}

///|
fn bit_width(max_val : Int32) -> Int32 {
  if max_val <= 0 {
    return 1
  }
  let mut bits = 0
  let mut v = max_val
  while v > 0 {
    bits = bits + 1
    v = v >> 1
  }
  bits
}

///|
/// Builds a `WaveletMatrix` from non-negative integers. Raises
/// `@spec.Refused::Capacity` if any value is negative.
pub fn WaveletMatrix::from_array(
  values : ArrayView[Int32],
) -> WaveletMatrix raise @spec.Refused {
  let n = values.length()
  let mut max_val = 0
  for v in values {
    if v < 0 {
      raise @spec.Refused::Capacity(got=v)
    }
    if v > max_val {
      max_val = v
    }
  }
  let sigma = if n == 0 { 0 } else { max_val + 1 }
  let levels = if n == 0 { 0 } else { bit_width(max_val) }
  let layers : Array[RsBitVec] = Array(capacity=levels)
  let zeros : Array[Int32] = Array(capacity=levels)
  let mut cur : Array[Int32] = Array(capacity=n)
  for v in values {
    cur.push(v)
  }
  for lv in 0..<levels {
    let bit = levels - 1 - lv
    let wcount = (n + 63) / 64
    let words : Array[UInt64] = Array::make(wcount, 0UL)
    let left : Array[Int32] = []
    let right : Array[Int32] = []
    for i in 0..<n {
      let v = cur[i]
      if ((v >> bit) & 1) == 1 {
        words[i >> 6] = words[i >> 6] | (1UL << (i & 63))
        right.push(v)
      } else {
        left.push(v)
      }
    }
    zeros.push(left.length())
    layers.push(RsBitVec::from_words(words, n))
    let next : Array[Int32] = Array(capacity=n)
    for x in left {
      next.push(x)
    }
    for x in right {
      next.push(x)
    }
    cur = next
  }
  { len: n, sigma, levels, layers, zeros, }
}

///|
/// Number of elements in the sequence.
pub fn WaveletMatrix::length(self : WaveletMatrix) -> Int32 {
  self.len
}

///|
/// Whether the sequence is empty.
pub fn WaveletMatrix::is_empty(self : WaveletMatrix) -> Bool {
  self.len == 0
}

///|
/// Exclusive upper bound `max + 1` of the alphabet (`0` when empty).
pub fn WaveletMatrix::alphabet_size(self : WaveletMatrix) -> Int32 {
  self.sigma
}

///|
/// Number of bit levels `ceil(log2(sigma))`.
pub fn WaveletMatrix::level_count(self : WaveletMatrix) -> Int32 {
  self.levels
}

///|
/// Returns the value at `pos`, or `None` if out of bounds.
pub fn WaveletMatrix::get(self : WaveletMatrix, pos : Int32) -> Int32? {
  if pos < 0 || pos >= self.len {
    return None
  }
  let mut idx = pos
  let mut val = 0
  for lv in 0..<self.levels {
    let layer = self.layers[lv]
    let bit = self.levels - 1 - lv
    if layer.at(idx) {
      val = val | (1 << bit)
      idx = self.zeros[lv] + layer.rank1(idx)
    } else {
      idx = layer.rank0(idx)
    }
  }
  Some(val)
}

///|
/// Returns the value at `pos`, aborting with callsite location if out of bounds.
#callsite(autofill(loc))
pub fn WaveletMatrix::at(
  self : WaveletMatrix,
  pos : Int32,
  loc~ : SourceLoc,
) -> Int32 {
  match self.get(pos) {
    Some(v) => v
    None =>
      abort(
        "\{loc}: moonstl: WaveletMatrix index \{pos} outside 0..\{self.len}",
      )
  }
}

///|
/// Indexing operator alias for `WaveletMatrix::at`.
#alias("_[_]")
pub fn WaveletMatrix::index(self : WaveletMatrix, pos : Int32) -> Int32 {
  self.at(pos)
}

///|
/// Count of `symbol` in `[0, pos)`.
pub fn WaveletMatrix::rank(
  self : WaveletMatrix,
  symbol : Int32,
  pos : Int32,
) -> Int32 {
  self.rank_range(symbol, 0, pos)
}

///|
/// Count of `symbol` in `[l, r)`.
pub fn WaveletMatrix::rank_range(
  self : WaveletMatrix,
  symbol : Int32,
  l : Int32,
  r : Int32,
) -> Int32 {
  if self.len == 0 || symbol < 0 || symbol >= self.sigma {
    return 0
  }
  let mut lo = if l < 0 { 0 } else if l > self.len { self.len } else { l }
  let mut hi = if r < lo { lo } else if r > self.len { self.len } else { r }
  if lo >= hi {
    return 0
  }
  for lv in 0..<self.levels {
    let layer = self.layers[lv]
    let bit = self.levels - 1 - lv
    if ((symbol >> bit) & 1) == 1 {
      lo = self.zeros[lv] + layer.rank1(lo)
      hi = self.zeros[lv] + layer.rank1(hi)
    } else {
      lo = layer.rank0(lo)
      hi = layer.rank0(hi)
    }
    if lo >= hi {
      return 0
    }
  }
  hi - lo
}

///|
/// Position of the `nth` (0-indexed) occurrence of `symbol`, or `None`.
pub fn WaveletMatrix::select(
  self : WaveletMatrix,
  symbol : Int32,
  nth : Int32,
) -> Int32? {
  if self.len == 0 || nth < 0 || symbol < 0 || symbol >= self.sigma {
    return None
  }
  let mut start = 0
  let mut end = self.len
  for lv in 0..<self.levels {
    let layer = self.layers[lv]
    let bit = self.levels - 1 - lv
    if ((symbol >> bit) & 1) == 1 {
      start = self.zeros[lv] + layer.rank1(start)
      end = self.zeros[lv] + layer.rank1(end)
    } else {
      start = layer.rank0(start)
      end = layer.rank0(end)
    }
    if start >= end {
      return None
    }
  }
  if nth >= end - start {
    return None
  }
  let mut idx = start + nth
  for step in 0..<self.levels {
    let lv = self.levels - 1 - step
    let layer = self.layers[lv]
    let bit = self.levels - 1 - lv
    if ((symbol >> bit) & 1) == 1 {
      match layer.select1(idx - self.zeros[lv]) {
        Some(p) => idx = p
        None => return None
      }
    } else {
      match layer.select0(idx) {
        Some(p) => idx = p
        None => return None
      }
    }
  }
  Some(idx)
}

///|
/// Returns the `k`-th smallest (0-indexed) element in `[l, r)`, or `None` if
/// the range is empty or `k` is out of range.
pub fn WaveletMatrix::range_kth(
  self : WaveletMatrix,
  l : Int32,
  r : Int32,
  k : Int32,
) -> Int32? {
  let mut lo = if l < 0 { 0 } else if l > self.len { self.len } else { l }
  let mut hi = if r < lo { lo } else if r > self.len { self.len } else { r }
  if k < 0 || k >= hi - lo {
    return None
  }
  let mut rem = k
  let mut val = 0
  for lv in 0..<self.levels {
    let layer = self.layers[lv]
    let bit = self.levels - 1 - lv
    let z_lo = layer.rank0(lo)
    let z_hi = layer.rank0(hi)
    let z_cnt = z_hi - z_lo
    if rem < z_cnt {
      lo = z_lo
      hi = z_hi
    } else {
      rem = rem - z_cnt
      val = val | (1 << bit)
      lo = self.zeros[lv] + (lo - z_lo)
      hi = self.zeros[lv] + (hi - z_hi)
    }
  }
  Some(val)
}

///|
/// Count of elements strictly less than `upper` in `[l, r)`.
pub fn WaveletMatrix::range_less(
  self : WaveletMatrix,
  l : Int32,
  r : Int32,
  upper : Int32,
) -> Int32 {
  let mut lo = if l < 0 { 0 } else if l > self.len { self.len } else { l }
  let mut hi = if r < lo { lo } else if r > self.len { self.len } else { r }
  if lo >= hi || upper <= 0 {
    return 0
  }
  if upper >= self.sigma {
    return hi - lo
  }
  let mut count = 0
  for lv in 0..<self.levels {
    let layer = self.layers[lv]
    let bit = self.levels - 1 - lv
    let z_lo = layer.rank0(lo)
    let z_hi = layer.rank0(hi)
    if ((upper >> bit) & 1) == 1 {
      count = count + (z_hi - z_lo)
      lo = self.zeros[lv] + (lo - z_lo)
      hi = self.zeros[lv] + (hi - z_hi)
    } else {
      lo = z_lo
      hi = z_hi
    }
    if lo >= hi {
      break
    }
  }
  count
}

///|
/// 2D orthogonal range count: number of positions `i in [l, r)` whose value
/// satisfies `val_lo <= A[i] < val_hi`.
pub fn WaveletMatrix::range_freq(
  self : WaveletMatrix,
  l : Int32,
  r : Int32,
  val_lo : Int32,
  val_hi : Int32,
) -> Int32 {
  if val_lo >= val_hi {
    0
  } else {
    self.range_less(l, r, val_hi) - self.range_less(l, r, val_lo)
  }
}

///|
/// Largest value strictly less than `upper` in `[l, r)`, or `None`.
pub fn WaveletMatrix::prev_value(
  self : WaveletMatrix,
  l : Int32,
  r : Int32,
  upper : Int32,
) -> Int32? {
  let cnt = self.range_less(l, r, upper)
  if cnt == 0 {
    None
  } else {
    self.range_kth(l, r, cnt - 1)
  }
}

///|
/// Smallest value `>= lower` in `[l, r)`, or `None`.
pub fn WaveletMatrix::next_value(
  self : WaveletMatrix,
  l : Int32,
  r : Int32,
  lower : Int32,
) -> Int32? {
  let cnt = self.range_less(l, r, lower)
  self.range_kth(l, r, cnt)
}

///|
/// Decodes the entire sequence into an array.
pub fn WaveletMatrix::to_array(self : WaveletMatrix) -> Array[Int32] {
  let out : Array[Int32] = Array(capacity=self.len)
  for i in 0..<self.len {
    out.push(self.at(i))
  }
  out
}

///|
/// Iterates all elements in order.
pub fn WaveletMatrix::iter(self : WaveletMatrix) -> Iter[Int32] {
  let mut idx = 0
  Iter::Iter(fn() {
    if idx >= self.len {
      None
    } else {
      let v = self.at(idx)
      idx = idx + 1
      Some(v)
    }
  })
}
