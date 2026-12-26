///|
/// The number of leading zero bits of a 64-bit word.
fn leading_zeros(value : UInt64) -> Int32 {
  if value == 0UL {
    64
  } else {
    value.clz()
  }
}

///|
let hll_sparse_bits : Int32 = 25

///|
let hll_sparse_m : Double = 33554432.0

///|
fn hll_packed_words(count : Int32) -> Int32 {
  (count * 6 + 63) / 64 + 1
}

///|
fn hll_get_reg(packed : Array[UInt64], index : Int32) -> Int32 {
  let bit_pos = index * 6
  let w = bit_pos >> 6
  let off = bit_pos & 63
  let lo = (packed[w] >> off) & 0x3FUL
  let combined = if off > 58 {
    (lo | (packed[w + 1] << (64 - off))) & 0x3FUL
  } else {
    lo
  }
  combined.to_uint().reinterpret_as_int()
}

///|
fn hll_set_reg(packed : Array[UInt64], index : Int32, val : Int32) -> Unit {
  let bit_pos = index * 6
  let w = bit_pos >> 6
  let off = bit_pos & 63
  let v = (val & 0x3F).to_uint64()
  let mask = 0x3FUL << off
  packed[w] = (packed[w] & (mask ^ 0xFFFFFFFFFFFFFFFFUL)) | (v << off)
  if off > 58 {
    let spill = off + 6 - 64
    let hi_mask = (1UL << spill) - 1UL
    packed[w + 1] = (packed[w + 1] & (hi_mask ^ 0xFFFFFFFFFFFFFFFFUL)) |
      (v >> (64 - off))
  }
}

///|
/// Encodes a 64-bit hash into a 32-bit HyperLogLog++ sparse entry:
/// - bit 0 == 1: low `25 - p` bits of the 25-bit prefix are all zero, so bits
///   `7..31` store the `p`-bit bucket + zero-flag and bits `1..6` store the
///   exact 6-bit rho' (`rho(w)` past bit 25);
/// - bit 0 == 0: bits `7..31` store the full 25-bit sparse index (from which
///   exact bucket `idx >> (25 - p)` and exact rank `clz(low bits) + 1` are
///   recovered losslessly on promotion!).
fn hll_encode_sparse(hash : UInt64, precision : Int32) -> UInt32 {
  let idx25 = ((hash >> (64 - hll_sparse_bits)) & 0x1FFFFFFUL).to_uint()
  let shift_diff = hll_sparse_bits - precision
  let low_mask : UInt32 = if shift_diff == 0 {
    0U
  } else {
    (1U << shift_diff) - 1U
  }
  if (idx25 & low_mask) == 0U {
    let rest = hash << hll_sparse_bits
    let mut rho_p = leading_zeros(rest) + 1
    if rho_p > 63 {
      rho_p = 63
    }
    (idx25 << 7) | ((rho_p.reinterpret_as_uint() & 0x3FU) << 1) | 1U
  } else {
    idx25 << 7
  }
}

///|
fn hll_decode_sparse(code : UInt32, precision : Int32) -> (Int32, Int32) {
  let idx25 = code >> 7
  let shift_diff = hll_sparse_bits - precision
  let bucket = (idx25 >> shift_diff).reinterpret_as_int()
  let ceiling = 64 - precision + 1
  let raw_rank = if (code & 1U) == 1U {
    let rho_p = ((code >> 1) & 0x3FU).reinterpret_as_int()
    shift_diff + rho_p
  } else {
    let low = (idx25 & ((1U << shift_diff) - 1U)).to_uint64() <<
      (64 - shift_diff)
    leading_zeros(low) + 1
  }
  let rank = if raw_rank > ceiling { ceiling } else { raw_rank }
  (bucket, rank)
}

///|
/// An estimate of how many distinct items were added, upgraded to
/// **HyperLogLog++** (Heule, Nunkesser, Hall — EDBT 2013):
/// starts in a compact 25-bit sorted sparse representation for low cardinalities,
/// automatically promotes to bit-packed 6-bit dense registers (`0.75 * 2^p`
/// bytes), and applies Heule empirical bias correction + linear counting
/// threshold interpolation across precisions `4..18`.
///
/// ```mbt check
/// test {
///   let log : @sketch.HyperLogLog[Int32] = @sketch.HyperLogLog::new(precision=12)
///   for i in 0..<1000 {
///     log.add(i)
///   }
///   let estimate = log.estimate()
///   assert_true(estimate > 900.0)
///   assert_true(estimate < 1100.0)
/// }
/// ```
#warnings("-unused_type_variable")
pub struct HyperLogLog[T] {
  seed : Int32
  precision : Int32
  registers : Array[Int32]
  priv mut is_sparse : Bool
  priv mut sparse : Array[UInt32]
  priv mut packed : Array[UInt64]
}

///|
fn sparse_limit(precision : Int32) -> Int32 {
  let m = 1 << precision
  let lim = m / 4
  if lim < 16 {
    16
  } else {
    lim
  }
}

///|
/// `precision` is the number of bits that choose the bucket, so the register
/// count is `2^precision`. The usual range is 4 to 18: below 4 the error is
/// unusable, above 18 the register array is no longer small.
pub fn[T] HyperLogLog::new(
  precision~ : Int32 = 14,
  hash_seed~ : Int32 = @spec.hash_seed(),
) -> HyperLogLog[T] raise @spec.Refused {
  if precision < 4 || precision > 18 {
    raise @spec.Refused::Precision(got=precision)
  }
  {
    seed: hash_seed,
    precision,
    registers: [],
    is_sparse: true,
    sparse: [],
    packed: [],
  }
}

///|
/// Whether the sketch is currently in compact sparse mode (`true`) or packed
/// 6-bit dense register mode (`false`).
pub fn[T] HyperLogLog::is_sparse_mode(self : HyperLogLog[T]) -> Bool {
  self.is_sparse
}

///|
fn[T] HyperLogLog::promote_to_dense(self : HyperLogLog[T]) -> Unit {
  if !self.is_sparse {
    return
  }
  let m = 1 << self.precision
  let packed : Array[UInt64] = Array::make(hll_packed_words(m), 0UL)
  for code in self.sparse {
    let (bucket, rank) = hll_decode_sparse(code, self.precision)
    if rank > hll_get_reg(packed, bucket) {
      hll_set_reg(packed, bucket, rank)
    }
  }
  self.packed = packed
  self.sparse = []
  self.is_sparse = false
}

///|
fn insert_sparse_sorted(arr : Array[UInt32], code : UInt32) -> Unit {
  let idx_mask = 0xFFFFFF80U
  let target_idx = code & idx_mask
  let mut lo = 0
  let mut hi = arr.length()
  while lo < hi {
    let mid = (lo + hi) / 2
    let cur_idx = arr[mid] & idx_mask
    if cur_idx < target_idx {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  if lo < arr.length() && (arr[lo] & idx_mask) == target_idx {
    if code > arr[lo] {
      arr[lo] = code
    }
  } else {
    arr.insert(lo, code)
  }
}

///|
/// Records `item` in the sketch; adding the same item twice changes nothing.
pub fn[T : Hash] HyperLogLog::add(self : HyperLogLog[T], item : T) -> Unit {
  let hash = hash_with_seed(item, self.seed)
  if self.is_sparse {
    let code = hll_encode_sparse(hash, self.precision)
    insert_sparse_sorted(self.sparse, code)
    if self.sparse.length() > sparse_limit(self.precision) {
      self.promote_to_dense()
    }
  } else {
    let bucket = (hash >> (64 - self.precision)).to_uint().reinterpret_as_int()
    let rest = hash << self.precision
    let mut rank = leading_zeros(rest) + 1
    let ceiling = 64 - self.precision + 1
    if rank > ceiling {
      rank = ceiling
    }
    if rank > hll_get_reg(self.packed, bucket) {
      hll_set_reg(self.packed, bucket, rank)
    }
  }
}

///|
/// The constant that corrects the harmonic mean for the register count.
fn hll_alpha(registers : Int32) -> Double {
  if registers == 16 {
    0.673
  } else if registers == 32 {
    0.697
  } else if registers == 64 {
    0.709
  } else {
    0.7213 / (1.0 + 1.079 / registers.to_double())
  }
}

///|
/// How many distinct items have been added, as an estimate with a standard
/// error near `1.04 / sqrt(2^precision)` in dense mode and near-exact linear
/// counting in sparse mode.
pub fn[T] HyperLogLog::estimate(self : HyperLogLog[T]) -> Double {
  if self.is_sparse {
    let k = self.sparse.length().to_double()
    if k == 0.0 {
      return 0.0
    }
    return hll_sparse_m * @math.ln(hll_sparse_m / (hll_sparse_m - k))
  }
  let m = 1 << self.precision
  let count = m.to_double()
  let mut sum = 0.0
  let mut zeros = 0
  for i in 0..<m {
    let reg = hll_get_reg(self.packed, i)
    sum = sum + @math.pow(2.0, -reg.to_double())
    if reg == 0 {
      zeros = zeros + 1
    }
  }
  let raw = hll_alpha(m) * count * count / sum
  let corrected = if raw <= 5.0 * count {
    let est = raw - hll_estimate_bias(raw, self.precision)
    if est < 0.0 {
      0.0
    } else {
      est
    }
  } else {
    raw
  }
  if zeros > 0 {
    let linear = count * @math.ln(count / zeros.to_double())
    if linear <= hll_threshold(self.precision) {
      return linear
    }
  }
  corrected
}

///|
/// Folds another log of the same precision into this one, commutatively across
/// sparse and dense representations.
pub fn[T] HyperLogLog::merge(
  self : HyperLogLog[T],
  other : HyperLogLog[T],
) -> Unit raise @spec.Refused {
  if self.precision != other.precision {
    raise @spec.Refused::Incompatible
  }
  if self.is_sparse && other.is_sparse {
    for code in other.sparse {
      insert_sparse_sorted(self.sparse, code)
    }
    if self.sparse.length() > sparse_limit(self.precision) {
      self.promote_to_dense()
    }
    return
  }
  if self.is_sparse {
    self.promote_to_dense()
  }
  if other.is_sparse {
    for code in other.sparse {
      let (bucket, rank) = hll_decode_sparse(code, self.precision)
      if rank > hll_get_reg(self.packed, bucket) {
        hll_set_reg(self.packed, bucket, rank)
      }
    }
  } else {
    let m = 1 << self.precision
    for i in 0..<m {
      let r = hll_get_reg(other.packed, i)
      if r > hll_get_reg(self.packed, i) {
        hll_set_reg(self.packed, i, r)
      }
    }
  }
}

///|
/// The number of bits the sketch reads from each hash.
pub fn[T] HyperLogLog::precision(self : HyperLogLog[T]) -> Int32 {
  self.precision
}

///|
/// Whether nothing has been added.
pub fn[T] HyperLogLog::is_empty(self : HyperLogLog[T]) -> Bool {
  if self.is_sparse {
    return self.sparse.is_empty()
  }
  for w in self.packed {
    if w != 0UL {
      return false
    }
  }
  true
}

///|
/// Sets every register back to zero, resetting to compact sparse mode.
pub fn[T] HyperLogLog::clear(self : HyperLogLog[T]) -> Unit {
  self.is_sparse = true
  self.sparse = []
  self.packed = []
}

///|
/// A copy that owns its registers: an add to either sketch leaves the other alone.
pub fn[T] HyperLogLog::copy(self : HyperLogLog[T]) -> HyperLogLog[T] {
  {
    seed: self.seed,
    precision: self.precision,
    registers: [],
    is_sparse: self.is_sparse,
    sparse: self.sparse.copy(),
    packed: self.packed.copy(),
  }
}
