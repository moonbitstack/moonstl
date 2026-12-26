///| Mergeable alpha-relative-error quantile sketch (Masson, Rim, Lee VLDB 2019).
///
/// Maps values logarithmically into bounded collapsible dense bins so any
/// quantile `q in [0, 1]` across arbitrary orders of magnitude is estimated
/// within relative error `<= alpha`.

///|
const DD_MIN_INDEXABLE : Double = 1.0e-9

///|
/// A mergeable quantile sketch with strict relative-error guarantee `alpha`
/// across positive, zero, and negative distributions.
struct DDSketch {
  alpha_val : Double
  gamma : Double
  multiplier : Double
  max_bins : Int32
  positive : DenseStore
  negative : DenseStore
  mut zero_count : Double
  mut min_val : Double
  mut max_val : Double
  mut sum_val : Double
  mut total_count : Double
}

///|
/// Creates a `DDSketch` guaranteeing relative error `<= alpha` (`0 < alpha < 1`)
/// with at most `max_bins` dense bins per sign.
pub fn DDSketch::new(
  alpha~ : Double = 0.01,
  max_bins~ : Int32 = 2048,
) -> DDSketch raise @spec.Refused {
  if !(alpha > 0.0 && alpha < 1.0) {
    raise @spec.Refused::Probability(got=alpha)
  }
  if max_bins <= 0 {
    raise @spec.Refused::Capacity(got=max_bins)
  }
  let gamma = (1.0 + alpha) / (1.0 - alpha)
  let multiplier = 1.0 / @math.ln(gamma)
  {
    alpha_val: alpha,
    gamma,
    multiplier,
    max_bins,
    positive: DenseStore::new(max_bins),
    negative: DenseStore::new(max_bins),
    zero_count: 0.0,
    min_val: 0.0,
    max_val: 0.0,
    sum_val: 0.0,
    total_count: 0.0,
  }
}

///|
fn DDSketch::key_of(self : DDSketch, positive_val : Double) -> Int32 {
  @math.ceil(@math.ln(positive_val) * self.multiplier).to_int()
}

///|
fn DDSketch::value_of(self : DDSketch, key : Int32) -> Double {
  2.0 * @math.pow(self.gamma, key.to_double()) / (1.0 + self.gamma)
}

///|
/// Adds one observation `value` (weight 1.0). `NaN` values are ignored.
pub fn DDSketch::add(self : DDSketch, value : Double) -> Unit {
  self.add_with_weight(value, 1.0)
}

///|
/// Adds `value` with positive `weight`. `NaN` or non-positive weights are ignored.
pub fn DDSketch::add_with_weight(
  self : DDSketch,
  value : Double,
  weight : Double,
) -> Unit {
  if value != value || weight != weight || weight <= 0.0 {
    return
  }
  if self.total_count == 0.0 {
    self.min_val = value
    self.max_val = value
  } else {
    if value < self.min_val {
      self.min_val = value
    }
    if value > self.max_val {
      self.max_val = value
    }
  }
  self.sum_val = self.sum_val + value * weight
  self.total_count = self.total_count + weight
  if value >= DD_MIN_INDEXABLE {
    self.positive.add(self.key_of(value), weight)
  } else if value <= -DD_MIN_INDEXABLE {
    self.negative.add(self.key_of(-value), weight)
  } else {
    self.zero_count = self.zero_count + weight
  }
}

///|
/// Estimates quantile `q` (`0.0 <= q <= 1.0`) within relative error `<= alpha`,
/// or `None` when the sketch is empty or `q` is out of range.
pub fn DDSketch::quantile(self : DDSketch, q : Double) -> Double? {
  if self.total_count == 0.0 || q != q || q < 0.0 || q > 1.0 {
    return None
  }
  if q == 0.0 {
    return Some(self.min_val)
  }
  if q == 1.0 {
    return Some(self.max_val)
  }
  let target = q * self.total_count
  let neg_count = self.negative.count
  if target <= neg_count && !self.negative.bins.is_empty() {
    let k = self.negative.key_at_rank_desc(target)
    return Some(-self.value_of(k))
  }
  let after_zero = neg_count + self.zero_count
  if target <= after_zero {
    return Some(0.0)
  }
  if !self.positive.bins.is_empty() {
    let k = self.positive.key_at_rank_asc(target - after_zero)
    return Some(self.value_of(k))
  }
  Some(self.max_val)
}

///|
/// Configured relative-error parameter `alpha`.
pub fn DDSketch::alpha(self : DDSketch) -> Double {
  self.alpha_val
}

///|
/// Total accumulated observation weight.
pub fn DDSketch::count(self : DDSketch) -> Double {
  self.total_count
}

///|
/// Whether no observations have been added.
pub fn DDSketch::is_empty(self : DDSketch) -> Bool {
  self.total_count == 0.0
}

///|
/// Exact minimum value seen, or `None` if empty.
pub fn DDSketch::min(self : DDSketch) -> Double? {
  if self.total_count == 0.0 {
    None
  } else {
    Some(self.min_val)
  }
}

///|
/// Exact maximum value seen, or `None` if empty.
pub fn DDSketch::max(self : DDSketch) -> Double? {
  if self.total_count == 0.0 {
    None
  } else {
    Some(self.max_val)
  }
}

///|
/// Sum of all weighted observations.
pub fn DDSketch::sum(self : DDSketch) -> Double {
  self.sum_val
}

///|
/// Resets all bins and statistics to empty.
pub fn DDSketch::clear(self : DDSketch) -> Unit {
  self.positive.clear()
  self.negative.clear()
  self.zero_count = 0.0
  self.min_val = 0.0
  self.max_val = 0.0
  self.sum_val = 0.0
  self.total_count = 0.0
}

///|
/// Returns an independent copy of this sketch.
pub fn DDSketch::copy(self : DDSketch) -> DDSketch {
  {
    alpha_val: self.alpha_val,
    gamma: self.gamma,
    multiplier: self.multiplier,
    max_bins: self.max_bins,
    positive: self.positive.copy(),
    negative: self.negative.copy(),
    zero_count: self.zero_count,
    min_val: self.min_val,
    max_val: self.max_val,
    sum_val: self.sum_val,
    total_count: self.total_count,
  }
}

///|
/// Merges `other` into `self` commutatively; refuses incompatible `alpha`.
pub fn DDSketch::merge(
  self : DDSketch,
  other : DDSketch,
) -> Unit raise @spec.Refused {
  let diff = self.alpha_val - other.alpha_val
  if diff > 1.0e-12 || diff < -1.0e-12 {
    raise @spec.Refused::Incompatible
  }
  if other.total_count == 0.0 {
    return
  }
  if self.total_count == 0.0 {
    self.min_val = other.min_val
    self.max_val = other.max_val
  } else {
    if other.min_val < self.min_val {
      self.min_val = other.min_val
    }
    if other.max_val > self.max_val {
      self.max_val = other.max_val
    }
  }
  self.positive.merge(other.positive)
  self.negative.merge(other.negative)
  self.zero_count = self.zero_count + other.zero_count
  self.sum_val = self.sum_val + other.sum_val
  self.total_count = self.total_count + other.total_count
}

///|
/// Encodes the sketch into a self-describing byte buffer.
pub fn DDSketch::encode(self : DDSketch) -> Bytes {
  let w = Writer::new()
  w.write_header(MAGIC_DDSKETCH)
  w.write_double(self.alpha_val)
  w.write_u32(self.max_bins.reinterpret_as_uint())
  w.write_double(self.zero_count)
  w.write_double(self.min_val)
  w.write_double(self.max_val)
  w.write_double(self.sum_val)
  w.write_double(self.total_count)
  write_store(w, self.positive)
  write_store(w, self.negative)
  w.to_bytes()
}

///|
/// Decodes a `DDSketch` previously written by [`DDSketch::encode`].
pub fn DDSketch::decode(bytes : BytesView) -> DDSketch raise @spec.Refused {
  let r = Reader::new(bytes)
  r.read_header(MAGIC_DDSKETCH)
  let alpha = r.read_double()
  let max_bins = r.read_u32().reinterpret_as_int()
  if !(alpha > 0.0 && alpha < 1.0) || max_bins <= 0 {
    decode_failure()
  }
  let zero_count = r.read_double()
  let min_val = r.read_double()
  let max_val = r.read_double()
  let sum_val = r.read_double()
  let total_count = r.read_double()
  let positive = read_store(r, max_bins)
  let negative = read_store(r, max_bins)
  r.expect_end()
  let gamma = (1.0 + alpha) / (1.0 - alpha)
  let multiplier = 1.0 / @math.ln(gamma)
  {
    alpha_val: alpha,
    gamma,
    multiplier,
    max_bins,
    positive,
    negative,
    zero_count,
    min_val,
    max_val,
    sum_val,
    total_count,
  }
}
