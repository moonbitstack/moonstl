///|
/// Quasi-succinct Elias-Fano representation of a monotone non-decreasing
/// sequence of unsigned 64-bit integers.
///
/// Each element's lowest `low_bits = floor(log2(max / n))` bits are bit-packed
/// contiguously while its upper bits are unary-encoded inside an `RsBitVec`,
/// achieving O(1) random access (`get`) and fast successor queries (`next_ge`).
#derive(Eq, Debug)
struct EliasFano {
  len : Int32
  low_bits : Int32
  lower : Array[UInt64]
  upper : RsBitVec
  max_val : UInt64
}

///|
pub extend EliasFano with Eq::{equal, not_equal}

///|
pub extend EliasFano with Debug::{to_repr}

///|
fn floor_log2_u64(x : UInt64) -> Int32 {
  if x <= 1UL {
    0
  } else {
    63 - x.clz()
  }
}

///|
fn write_low(
  words : Array[UInt64],
  bit_pos : Int32,
  width : Int32,
  val : UInt64,
) -> Unit {
  if width == 0 {
    return
  }
  let w = bit_pos >> 6
  let off = bit_pos & 63
  let mask = if width == 64 {
    0xFFFFFFFFFFFFFFFFUL
  } else {
    (1UL << width) - 1UL
  }
  let v = val & mask
  words[w] = words[w] | (v << off)
  if off + width > 64 {
    words[w + 1] = words[w + 1] | (v >> (64 - off))
  }
}

///|
fn read_low(words : Array[UInt64], bit_pos : Int32, width : Int32) -> UInt64 {
  if width == 0 {
    return 0UL
  }
  let w = bit_pos >> 6
  let off = bit_pos & 63
  let mask = if width == 64 {
    0xFFFFFFFFFFFFFFFFUL
  } else {
    (1UL << width) - 1UL
  }
  let lo = words[w] >> off
  let combined = if off + width > 64 {
    lo | (words[w + 1] << (64 - off))
  } else {
    lo
  }
  combined & mask
}

///|
/// Builds an `EliasFano` structure from a monotone non-decreasing sequence.
/// Raises `@spec.Refused::NonMonotone` if any element decreases.
pub fn EliasFano::from_sorted(
  values : ArrayView[UInt64],
) -> EliasFano raise @spec.Refused {
  let n = values.length()
  if n == 0 {
    return {
      len: 0,
      low_bits: 0,
      lower: [],
      upper: RsBitVec::from_words([], 0),
      max_val: 0UL,
    }
  }
  for i in 1..<n {
    if values[i] < values[i - 1] {
      raise @spec.Refused::NonMonotone(got=values[i], limit=values[i - 1])
    }
  }
  let max_val = values[n - 1]
  let ratio = max_val / n.to_uint64()
  let mut low_bits = if ratio <= 1UL { 0 } else { floor_log2_u64(ratio) }
  // Ensure upper-bit universe fits comfortably in Int32 bit vector indexing.
  while low_bits < 63 && max_val >> low_bits > 100000000UL {
    low_bits = low_bits + 1
  }
  let lower_words = (n * low_bits + 63) / 64 + 1
  let lower : Array[UInt64] = Array::make(lower_words, 0UL)
  let upper_max = (max_val >> low_bits).to_uint().reinterpret_as_int()
  let upper_len = n + upper_max + 1
  let upper_words : Array[UInt64] = Array::make((upper_len + 63) / 64, 0UL)
  let low_mask = if low_bits == 0 { 0UL } else { (1UL << low_bits) - 1UL }
  for i in 0..<n {
    let v = values[i]
    if low_bits > 0 {
      write_low(lower, i * low_bits, low_bits, v & low_mask)
    }
    let pos = (v >> low_bits).to_uint().reinterpret_as_int() + i
    upper_words[pos >> 6] = upper_words[pos >> 6] | (1UL << (pos & 63))
  }
  {
    len: n,
    low_bits,
    lower,
    upper: RsBitVec::from_words(upper_words, upper_len),
    max_val,
  }
}

///|
/// Number of encoded integers.
pub fn EliasFano::length(self : EliasFano) -> Int32 {
  self.len
}

///|
/// Whether the sequence is empty.
pub fn EliasFano::is_empty(self : EliasFano) -> Bool {
  self.len == 0
}

///|
/// Total bits used (lower bit array + upper `RsBitVec` + directory overhead).
pub fn EliasFano::bits_used(self : EliasFano) -> Int32 {
  self.lower.length() * 64 + self.upper.length() + self.upper.overhead_bits()
}

///|
/// Returns the element at `index` in O(1) time, or `None` if out of bounds.
pub fn EliasFano::get(self : EliasFano, index : Int32) -> UInt64? {
  if index < 0 || index >= self.len {
    return None
  }
  match self.upper.select1(index) {
    None => None
    Some(pos) => {
      let hi = (pos - index).to_uint64()
      let lo = read_low(self.lower, index * self.low_bits, self.low_bits)
      Some((hi << self.low_bits) | lo)
    }
  }
}

///|
/// Returns the element at `index`, aborting with callsite location if out of bounds.
#callsite(autofill(loc))
pub fn EliasFano::at(
  self : EliasFano,
  index : Int32,
  loc~ : SourceLoc,
) -> UInt64 {
  match self.get(index) {
    Some(v) => v
    None =>
      abort("\{loc}: moonstl: EliasFano index \{index} outside 0..\{self.len}")
  }
}

///|
/// Indexing operator alias for `EliasFano::at`.
#alias("_[_]")
pub fn EliasFano::index(self : EliasFano, index : Int32) -> UInt64 {
  self.at(index)
}

///|
/// Finds `(index, value)` of the first element `>= target`, or `None` when
/// `target` exceeds every element in the sequence.
pub fn EliasFano::next_ge(
  self : EliasFano,
  target : UInt64,
) -> (Int32, UInt64)? {
  if self.len == 0 || target > self.max_val {
    return None
  }
  let target_hi = (target >> self.low_bits).to_uint().reinterpret_as_int()
  let mut idx = if target_hi == 0 {
    0
  } else {
    match self.upper.select0(target_hi - 1) {
      Some(zpos) => {
        let cand = zpos + 1 - target_hi
        if cand < 0 {
          0
        } else {
          cand
        }
      }
      None => return None
    }
  }
  while idx < self.len {
    let v = self.at(idx)
    if v >= target {
      return Some((idx, v))
    }
    idx = idx + 1
  }
  None
}

///|
/// Finds `(index, value)` of the last element `<= target`, or `None` when all
/// elements are strictly greater than `target`.
pub fn EliasFano::predecessor(
  self : EliasFano,
  target : UInt64,
) -> (Int32, UInt64)? {
  if self.len == 0 {
    return None
  }
  if target >= self.max_val {
    return Some((self.len - 1, self.max_val))
  }
  match self.next_ge(target + 1UL) {
    Some((idx, _)) =>
      if idx == 0 {
        None
      } else {
        Some((idx - 1, self.at(idx - 1)))
      }
    None => Some((self.len - 1, self.max_val))
  }
}

///|
/// Decodes all elements into an array.
pub fn EliasFano::to_array(self : EliasFano) -> Array[UInt64] {
  let out : Array[UInt64] = Array(capacity=self.len)
  for i in 0..<self.len {
    out.push(self.at(i))
  }
  out
}

///|
/// Iterates decoded elements in order.
pub fn EliasFano::iter(self : EliasFano) -> Iter[UInt64] {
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
