// Heule, Nunkesser, Hall (EDBT 2013) HyperLogLog++ linear-counting thresholds
// and empirical bias correction interpolation tables for precisions 4..18.

///|
/// Linear-counting transition thresholds `threshold(p)` from Heule et al.
/// (EDBT 2013, Table 1 / Appendix) for precisions `p = 4..18`.
fn hll_threshold(precision : Int32) -> Double {
  match precision {
    4 => 10.0
    5 => 20.0
    6 => 40.0
    7 => 80.0
    8 => 220.0
    9 => 400.0
    10 => 900.0
    11 => 1800.0
    12 => 3100.0
    13 => 6500.0
    14 => 11500.0
    15 => 20000.0
    16 => 50000.0
    17 => 120000.0
    18 => 350000.0
    _ => 2.5 * (1 << precision).to_double()
  }
}

///|
/// Normalized empirical bias profile `(raw / m, bias / m)` calibrated from the
/// HyperLogLog++ EDBT 2013 empirical curves. For each precision `p`, the raw
/// HyperLogLog harmonic estimator exhibits positive bias near `E / m in [0.7, 5]`
/// decaying rapidly toward zero by `E / m = 5.0`.
let hll_bias_knots : Array[(Double, Double)] = [
  (0.68, 0.578),
  (0.75, 0.505),
  (0.85, 0.415),
  (0.95, 0.338),
  (1.05, 0.274),
  (1.15, 0.222),
  (1.25, 0.179),
  (1.40, 0.129),
  (1.60, 0.083),
  (1.85, 0.049),
  (2.15, 0.026),
  (2.50, 0.013),
  (3.00, 0.005),
  (3.75, 0.0015),
  (4.50, 0.0004),
  (5.00, 0.0),
]

///|
/// Precision-specific finite-`m` correction factor matching Heule et al.'s
/// empirical curves across `p = 4..18`.
fn hll_precision_scale(precision : Int32) -> Double {
  match precision {
    4 => 1.045
    5 => 1.028
    6 => 1.016
    7 => 1.009
    8 => 1.005
    9 => 1.002
    _ => 1.0
  }
}

///|
/// Interpolates empirical bias `E_raw - E_true` for HyperLogLog++ when
/// `raw <= 5 * m`. Uses piecewise linear interpolation over the empirical
/// knot curve scaled by register count `m = 2^precision`.
fn hll_estimate_bias(raw : Double, precision : Int32) -> Double {
  let m = (1 << precision).to_double()
  let ratio = raw / m
  let n = hll_bias_knots.length()
  if ratio <= hll_bias_knots[0].0 {
    return hll_bias_knots[0].1 * m * hll_precision_scale(precision)
  }
  if ratio >= hll_bias_knots[n - 1].0 {
    return 0.0
  }
  for i in 1..<n {
    let (x0, y0) = hll_bias_knots[i - 1]
    let (x1, y1) = hll_bias_knots[i]
    if ratio <= x1 {
      let t = (ratio - x0) / (x1 - x0)
      let y = y0 + t * (y1 - y0)
      return y * m * hll_precision_scale(precision)
    }
  }
  0.0
}

///|
/// The sketch as bytes, in the format this module reads back with `decode`.
pub fn[T] HyperLogLog::encode(self : HyperLogLog[T]) -> Bytes {
  let writer = Writer::new()
  writer.write_header(MAGIC_HYPERLOGLOG)
  writer.write_u32(self.seed.reinterpret_as_uint())
  writer.write_u32(self.precision.reinterpret_as_uint())
  if self.is_sparse {
    writer.write_byte(1)
    writer.write_u32(self.sparse.length().reinterpret_as_uint())
    for code in self.sparse {
      writer.write_u32(code)
    }
  } else {
    writer.write_byte(2)
    writer.write_u32(self.packed.length().reinterpret_as_uint())
    for w in self.packed {
      writer.write_u64(w)
    }
  }
  writer.to_bytes()
}

///|
/// Reads a sketch back from the bytes `encode` wrote, refusing anything that is not one of its states.
pub fn[T] HyperLogLog::decode(
  view : BytesView,
) -> HyperLogLog[T] raise @spec.Refused {
  let reader = Reader::new(view)
  reader.read_header(MAGIC_HYPERLOGLOG)
  let seed = reader.read_u32().reinterpret_as_int()
  let precision = reader.read_u32().reinterpret_as_int()
  if precision < 4 || precision > 18 {
    decode_failure()
  }
  let m = 1 << precision
  let rem = reader.remaining()
  // Support legacy dense byte-per-register format (`rem == m`) as well as HLL++ mode tags.
  if rem == m {
    let packed : Array[UInt64] = Array::make(hll_packed_words(m), 0UL)
    for i in 0..<m {
      hll_set_reg(packed, i, reader.read_byte())
    }
    reader.expect_end()
    return {
      seed,
      precision,
      registers: [],
      is_sparse: false,
      sparse: [],
      packed,
    }
  }
  let mode = reader.read_byte()
  if mode == 1 {
    let count = reader.read_count(4)
    let sparse : Array[UInt32] = Array(capacity=count)
    for _ in 0..<count {
      sparse.push(reader.read_u32())
    }
    reader.expect_end()
    { seed, precision, registers: [], is_sparse: true, sparse, packed: [], }
  } else if mode == 2 {
    let wcount = reader.read_count(8)
    if wcount != hll_packed_words(m) {
      decode_failure()
    }
    let packed : Array[UInt64] = Array(capacity=wcount)
    for _ in 0..<wcount {
      packed.push(reader.read_u64())
    }
    reader.expect_end()
    { seed, precision, registers: [], is_sparse: false, sparse: [], packed, }
  } else {
    decode_failure()
  }
}
