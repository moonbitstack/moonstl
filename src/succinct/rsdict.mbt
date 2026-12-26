///|
/// Two-level succinct rank/select directory over a static bit vector.
///
/// Each 2048-bit superblock stores one 32-bit absolute prefix popcount plus
/// three 11-bit relative 512-bit sub-block offsets packed into a single `UInt32`
/// (64 directory bits per 2048 raw bits = 3.125% overhead, strictly `< 3.5%`).
/// `rank1`/`rank0` run in O(1) time (at most 8 word popcounts), and
/// `select1`/`select0` locate the target superblock and scan within one 512-bit
/// block using hardware trailing-zero counts.
#derive(Eq, Debug)
struct RsBitVec {
  words : Array[UInt64]
  len : Int32
  ones : Int32
  superblocks : Array[Int32]
  blocks : Array[UInt32]
}

///|
pub extend RsBitVec with Eq::{equal, not_equal}

///|
pub extend RsBitVec with Debug::{to_repr}

///|
fn build_rs(raw_words : Array[UInt64], len : Int32) -> RsBitVec {
  let clamped = if len < 0 { 0 } else { len }
  let wcount = (clamped + 63) / 64
  let words : Array[UInt64] = Array(capacity=wcount)
  for i in 0..<wcount {
    words.push(if i < raw_words.length() { raw_words[i] } else { 0UL })
  }
  if clamped % 64 != 0 && wcount > 0 {
    let mask = (1UL << (clamped & 63)) - 1UL
    words[wcount - 1] = words[wcount - 1] & mask
  }
  let sb_count = (clamped + 2047) / 2048
  let superblocks : Array[Int32] = Array(capacity=sb_count)
  let blocks : Array[UInt32] = Array(capacity=sb_count)
  let mut total = 0
  for sb in 0..<sb_count {
    superblocks.push(total)
    let base_w = sb * 32
    let mut local_ones = 0
    let mut packed : UInt32 = 0U
    for sub in 0..<4 {
      if sub > 0 {
        packed = packed |
          ((local_ones.reinterpret_as_uint() & 0x7FFU) << ((sub - 1) * 11))
      }
      let start_w = base_w + sub * 8
      let end_w = if start_w + 8 < wcount { start_w + 8 } else { wcount }
      for w in start_w..<end_w {
        local_ones = local_ones + words[w].popcnt()
      }
    }
    blocks.push(packed)
    total = total + local_ones
  }
  { words, len: clamped, ones: total, superblocks, blocks, }
}

///|
/// Builds an `RsBitVec` from packed 64-bit words and bit length `len`.
pub fn RsBitVec::from_words(words : Array[UInt64], len : Int32) -> RsBitVec {
  build_rs(words, len)
}

///|
/// Builds an `RsBitVec` from an array view of booleans.
pub fn RsBitVec::from_bits(bits : ArrayView[Bool]) -> RsBitVec {
  let n = bits.length()
  let wcount = (n + 63) / 64
  let words : Array[UInt64] = Array::make(wcount, 0UL)
  for i in 0..<n {
    if bits[i] {
      words[i >> 6] = words[i >> 6] | (1UL << (i & 63))
    }
  }
  build_rs(words, n)
}

///|
/// Builds an `RsBitVec` from a `@seq.BitVec`.
pub fn RsBitVec::from_bitvec(bv : @seq.BitVec) -> RsBitVec {
  let blocks = bv.blocks()
  let words : Array[UInt64] = Array(capacity=blocks.length())
  for w in blocks {
    words.push(w)
  }
  build_rs(words, bv.length())
}

///|
/// Total number of bits.
pub fn RsBitVec::length(self : RsBitVec) -> Int32 {
  self.len
}

///|
/// Whether the bitvector is empty.
pub fn RsBitVec::is_empty(self : RsBitVec) -> Bool {
  self.len == 0
}

///|
/// Total number of `1` bits.
pub fn RsBitVec::count_ones(self : RsBitVec) -> Int32 {
  self.ones
}

///|
/// Total number of `0` bits.
pub fn RsBitVec::count_zeros(self : RsBitVec) -> Int32 {
  self.len - self.ones
}

///|
/// Directory metadata bits stored in addition to the raw bit payload.
pub fn RsBitVec::overhead_bits(self : RsBitVec) -> Int32 {
  self.superblocks.length() * 64
}

///|
/// Ratio of directory metadata bits to raw bit length (asymptotically 3.125%).
pub fn RsBitVec::overhead_ratio(self : RsBitVec) -> Double {
  if self.len == 0 {
    0.0
  } else {
    self.overhead_bits().to_double() / self.len.to_double()
  }
}

///|
/// Returns the bit at `index`, or `None` if out of bounds.
pub fn RsBitVec::get(self : RsBitVec, index : Int32) -> Bool? {
  if index < 0 || index >= self.len {
    None
  } else {
    Some(((self.words[index >> 6] >> (index & 63)) & 1UL) != 0UL)
  }
}

///|
/// Returns the bit at `index`, aborting with caller location if out of bounds.
#callsite(autofill(loc))
pub fn RsBitVec::at(self : RsBitVec, index : Int32, loc~ : SourceLoc) -> Bool {
  match self.get(index) {
    Some(v) => v
    None =>
      abort("\{loc}: moonstl: RsBitVec index \{index} outside 0..\{self.len}")
  }
}

///|
/// Indexing operator alias for `RsBitVec::at`.
#alias("_[_]")
pub fn RsBitVec::index(self : RsBitVec, index : Int32) -> Bool {
  self.at(index)
}

///|
fn sub_offset(packed : UInt32, sub : Int32) -> Int32 {
  if sub == 0 {
    0
  } else {
    ((packed >> ((sub - 1) * 11)) & 0x7FFU).reinterpret_as_int()
  }
}

///|
/// Number of `1` bits in `[0, pos)` in O(1) time (clamped to `[0, length]`).
pub fn RsBitVec::rank1(self : RsBitVec, pos : Int32) -> Int32 {
  if pos <= 0 {
    return 0
  }
  if pos >= self.len {
    return self.ones
  }
  let sb = pos >> 11
  let sub = (pos >> 9) & 3
  let mut acc = self.superblocks[sb] + sub_offset(self.blocks[sb], sub)
  let start_w = (sb << 5) + (sub << 3)
  let target_w = pos >> 6
  for w in start_w..<target_w {
    acc = acc + self.words[w].popcnt()
  }
  let rem = pos & 63
  if rem != 0 {
    acc = acc + (self.words[target_w] & ((1UL << rem) - 1UL)).popcnt()
  }
  acc
}

///|
/// Number of `0` bits in `[0, pos)` in O(1) time (clamped to `[0, length]`).
pub fn RsBitVec::rank0(self : RsBitVec, pos : Int32) -> Int32 {
  let clamped = if pos <= 0 {
    0
  } else if pos >= self.len {
    self.len
  } else {
    pos
  }
  clamped - self.rank1(clamped)
}

///|
fn select_bit_in_word(word : UInt64, kth : Int32) -> Int32 {
  let mut w = word
  let mut rem = kth
  while rem > 0 {
    w = w & (w - 1UL)
    rem = rem - 1
  }
  w.ctz()
}

///|
/// Position of the `k`-th (0-indexed) `1` bit, or `None` if `k < 0` or
/// `k >= count_ones()`.
pub fn RsBitVec::select1(self : RsBitVec, k : Int32) -> Int32? {
  if k < 0 || k >= self.ones {
    return None
  }
  let mut lo = 0
  let mut hi = self.superblocks.length() - 1
  while lo < hi {
    let mid = lo + (hi - lo + 1) / 2
    if self.superblocks[mid] <= k {
      lo = mid
    } else {
      hi = mid - 1
    }
  }
  let sb = lo
  let mut rem = k - self.superblocks[sb]
  let packed = self.blocks[sb]
  let mut sub = 0
  while sub < 3 {
    let next_off = sub_offset(packed, sub + 1)
    if next_off <= rem {
      sub = sub + 1
    } else {
      break
    }
  }
  rem = rem - sub_offset(packed, sub)
  let mut w = (sb << 5) + (sub << 3)
  while w < self.words.length() {
    let c = self.words[w].popcnt()
    if rem < c {
      return Some((w << 6) + select_bit_in_word(self.words[w], rem))
    }
    rem = rem - c
    w = w + 1
  }
  None
}

///|
/// Position of the `k`-th (0-indexed) `0` bit, or `None` if `k < 0` or
/// `k >= count_zeros()`.
pub fn RsBitVec::select0(self : RsBitVec, k : Int32) -> Int32? {
  if k < 0 || k >= self.count_zeros() {
    return None
  }
  let mut lo = 0
  let mut hi = self.superblocks.length() - 1
  while lo < hi {
    let mid = lo + (hi - lo + 1) / 2
    let zeros_before = (mid << 11) - self.superblocks[mid]
    if zeros_before <= k {
      lo = mid
    } else {
      hi = mid - 1
    }
  }
  let sb = lo
  let sb_zeros = (sb << 11) - self.superblocks[sb]
  let mut rem = k - sb_zeros
  let packed = self.blocks[sb]
  let mut sub = 0
  while sub < 3 {
    let next_zeros = ((sub + 1) << 9) - sub_offset(packed, sub + 1)
    if next_zeros <= rem {
      sub = sub + 1
    } else {
      break
    }
  }
  rem = rem - ((sub << 9) - sub_offset(packed, sub))
  let mut w = (sb << 5) + (sub << 3)
  while w < self.words.length() {
    let base = w << 6
    let width = if base + 64 <= self.len { 64 } else { self.len - base }
    let inv = self.words[w] ^ 0xFFFFFFFFFFFFFFFFUL
    let masked = if width == 64 { inv } else { inv & ((1UL << width) - 1UL) }
    let c = masked.popcnt()
    if rem < c {
      return Some(base + select_bit_in_word(masked, rem))
    }
    rem = rem - c
    w = w + 1
  }
  None
}

///|
/// Iterates all bits from `0` to `length() - 1`.
pub fn RsBitVec::iter(self : RsBitVec) -> Iter[Bool] {
  let mut idx = 0
  Iter::Iter(fn() {
    if idx >= self.len {
      None
    } else {
      let v = ((self.words[idx >> 6] >> (idx & 63)) & 1UL) != 0UL
      idx = idx + 1
      Some(v)
    }
  })
}
