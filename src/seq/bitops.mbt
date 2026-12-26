///|
/// How many of the bits are clear.
pub fn BitVec::count_zeros(self : BitVec) -> Int32 {
  self.bits - self.count_ones()
}

///|
/// Number of `1` bits in `[0, index)`, clamped to `[0, length]`.
pub fn BitVec::rank1(self : BitVec, index : Int32) -> Int32 {
  let clamped = if index <= 0 {
    return 0
  } else if index > self.bits {
    self.bits
  } else {
    index
  }
  let word = word_of(clamped)
  let mut count = popcount_upto(self.words, word)
  if word < self.words.length() && (clamped & 63) != 0 {
    let mask = bit_mask(clamped) - 1UL
    count = count + (self.words[word] & mask).popcnt()
  }
  count
}

///|
/// Number of `0` bits in `[0, index)`, clamped to `[0, length]`.
pub fn BitVec::rank0(self : BitVec, index : Int32) -> Int32 {
  let clamped = if index <= 0 {
    0
  } else if index > self.bits {
    self.bits
  } else {
    index
  }
  clamped - self.rank1(clamped)
}

///|
/// Position of the `n`-th (0-indexed) `1` bit, or `None` if fewer than `n + 1`
/// set bits exist.
pub fn BitVec::select1(self : BitVec, n : Int32) -> Int32? {
  if n < 0 {
    return None
  }
  let mut remaining = n
  for word in 0..<self.words.length() {
    let count = self.words[word].popcnt()
    if remaining < count {
      let w = self.words[word]
      for bit in 0..<64 {
        let pos = (word << 6) + bit
        if pos >= self.bits {
          return None
        }
        if (w & (1UL << bit)) != 0UL {
          if remaining == 0 {
            return Some(pos)
          }
          remaining = remaining - 1
        }
      }
    }
    remaining = remaining - count
  }
  None
}

///|
/// Position of the `n`-th (0-indexed) `0` bit, or `None` if fewer than `n + 1`
/// zero bits exist.
pub fn BitVec::select0(self : BitVec, n : Int32) -> Int32? {
  if n < 0 {
    return None
  }
  let mut remaining = n
  for word in 0..<self.words.length() {
    let base = word << 6
    let width = if base + 64 <= self.bits { 64 } else { self.bits - base }
    let w = self.words[word]
    let zeros = width - w.popcnt()
    if remaining < zeros {
      for bit in 0..<width {
        if (w & (1UL << bit)) == 0UL {
          if remaining == 0 {
            return Some(base + bit)
          }
          remaining = remaining - 1
        }
      }
    }
    remaining = remaining - zeros
  }
  None
}

///|
/// Word-level bitwise AND into a new `BitVec` (length equals the shorter of the two).
pub fn BitVec::bit_and(self : BitVec, other : BitVec) -> BitVec {
  let len = if self.bits < other.bits { self.bits } else { other.bits }
  let wlen = words_for(len)
  let words : Array[UInt64] = Array(capacity=wlen)
  for i in 0..<wlen {
    words.push(self.words[i] & other.words[i])
  }
  let out : BitVec = { words, bits: len, }
  out.mask_tail()
  out
}

///|
/// Word-level bitwise OR into a new `BitVec` (length equals the longer of the two).
pub fn BitVec::bit_or(self : BitVec, other : BitVec) -> BitVec {
  let len = if self.bits > other.bits { self.bits } else { other.bits }
  let wlen = words_for(len)
  let words : Array[UInt64] = Array(capacity=wlen)
  for i in 0..<wlen {
    let a = if i < self.words.length() { self.words[i] } else { 0UL }
    let b = if i < other.words.length() { other.words[i] } else { 0UL }
    words.push(a | b)
  }
  let out : BitVec = { words, bits: len, }
  out.mask_tail()
  out
}

///|
/// Word-level bitwise XOR into a new `BitVec` (length equals the longer of the two).
pub fn BitVec::bit_xor(self : BitVec, other : BitVec) -> BitVec {
  let len = if self.bits > other.bits { self.bits } else { other.bits }
  let wlen = words_for(len)
  let words : Array[UInt64] = Array(capacity=wlen)
  for i in 0..<wlen {
    let a = if i < self.words.length() { self.words[i] } else { 0UL }
    let b = if i < other.words.length() { other.words[i] } else { 0UL }
    words.push(a ^ b)
  }
  let out : BitVec = { words, bits: len, }
  out.mask_tail()
  out
}

///|
/// Word-level bitwise NOT into a new `BitVec`, keeping bits past `length` zero.
pub fn BitVec::bit_not(self : BitVec) -> BitVec {
  let words : Array[UInt64] = Array(capacity=self.words.length())
  for w in self.words {
    words.push(w ^ 0xFFFFFFFFFFFFFFFFUL)
  }
  let out : BitVec = { words, bits: self.bits, }
  out.mask_tail()
  out
}

///|
/// In-place word-level bitwise AND with `other` (trailing bits beyond `other` cleared).
pub fn BitVec::and_in_place(self : BitVec, other : BitVec) -> Unit {
  for i in 0..<self.words.length() {
    let rhs = if i < other.words.length() { other.words[i] } else { 0UL }
    self.words[i] = self.words[i] & rhs
  }
  self.mask_tail()
}

///|
/// In-place word-level bitwise OR with `other` (truncated to `self.length()`).
pub fn BitVec::or_in_place(self : BitVec, other : BitVec) -> Unit {
  let limit = if self.words.length() < other.words.length() {
    self.words.length()
  } else {
    other.words.length()
  }
  for i in 0..<limit {
    self.words[i] = self.words[i] | other.words[i]
  }
  self.mask_tail()
}

///|
/// In-place word-level bitwise XOR with `other` (truncated to `self.length()`).
pub fn BitVec::xor_in_place(self : BitVec, other : BitVec) -> Unit {
  let limit = if self.words.length() < other.words.length() {
    self.words.length()
  } else {
    other.words.length()
  }
  for i in 0..<limit {
    self.words[i] = self.words[i] ^ other.words[i]
  }
  self.mask_tail()
}

///|
/// In-place word-level bitwise NOT over `0..<self.length()`.
pub fn BitVec::not_in_place(self : BitVec) -> Unit {
  for i in 0..<self.words.length() {
    self.words[i] = self.words[i] ^ 0xFFFFFFFFFFFFFFFFUL
  }
  self.mask_tail()
}
