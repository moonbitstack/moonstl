///|
/// A set of non-negative integers stored as bits: membership is a bit test, and
/// the set operations run word by word. `length` counts the elements, not the
/// range, because the range has no ceiling.
///
/// ```mbt check
/// test {
///   let set : @seq.BitSet = @seq.BitSet::new()
///   @test.assert_eq(set.insert(3), true)
///   @test.assert_eq(set.insert(3), false)
///   @test.assert_eq(set.contains(3), true)
///   @test.assert_eq(set.length(), 1)
///   @test.assert_eq(set.select(0), Some(3))
///   @test.assert_eq(set.rank(4), 1)
/// }
/// ```
pub struct BitSet {
  words : Array[UInt64]
}

///|
/// An empty set with room for `capacity` bits.
pub fn BitSet::new(capacity~ : Int32 = 0) -> BitSet {
  let words : Array[UInt64] = []
  if capacity > 0 {
    words.reserve_capacity(words_for(capacity))
  }
  { words, }
}

///|
fn BitSet::grow(self : BitSet, index : Int32) -> Unit {
  let needed = words_for(index + 1)
  while self.words.length() < needed {
    self.words.push(0)
  }
}

///|
/// Adds `index` and reports whether it was new.
pub fn BitSet::insert(self : BitSet, index : Int32) -> Bool {
  if index < 0 {
    return false
  }
  self.grow(index)
  let word = word_of(index)
  let mask = bit_mask(index)
  if (self.words[word] & mask) != 0 {
    false
  } else {
    self.words[word] = self.words[word] | mask
    true
  }
}

///|
/// Clears the bit at `index` and reports whether it was set.
pub fn BitSet::remove(self : BitSet, index : Int32) -> Bool {
  if index < 0 || word_of(index) >= self.words.length() {
    return false
  }
  let word = word_of(index)
  let mask = bit_mask(index)
  if (self.words[word] & mask) == 0 {
    false
  } else {
    self.words[word] = self.words[word] & (mask ^ 0xFFFFFFFFFFFFFFFF)
    true
  }
}

///|
/// Whether the bit at `index` is set.
pub fn BitSet::contains(self : BitSet, index : Int32) -> Bool {
  if index < 0 || word_of(index) >= self.words.length() {
    false
  } else {
    (self.words[word_of(index)] & bit_mask(index)) != 0
  }
}

///|
/// How many elements are smaller than `index`, which is the position a `select`
/// would report and the count of set bits in `[0, index)`.
pub fn BitSet::rank(self : BitSet, index : Int32) -> Int32 {
  if index <= 0 {
    return 0
  }
  let word = word_of(index)
  let mut count = popcount_upto(self.words, word)
  if word < self.words.length() && (index & 63) != 0 {
    let mask = bit_mask(index) - 1
    count = count + (self.words[word] & mask).popcnt()
  }
  count
}

///|
/// How many non-negative integers smaller than `index` are absent from the set
/// (the count of zero bits in `[0, index)`).
pub fn BitSet::rank0(self : BitSet, index : Int32) -> Int32 {
  if index <= 0 {
    0
  } else {
    index - self.rank(index)
  }
}

///|
/// The element at position `n` in increasing order, or `None` when the set holds
/// no such position.
pub fn BitSet::select(self : BitSet, n : Int32) -> Int32? {
  if n < 0 {
    return None
  }
  let mut remaining = n
  let mut word = 0
  while word < self.words.length() {
    let count = self.words[word].popcnt()
    if remaining < count {
      let mut bit = 0
      while bit < 64 {
        if (self.words[word] & bit_mask(bit)) != 0 {
          if remaining == 0 {
            return Some((word << 6) + bit)
          }
          remaining = remaining - 1
        }
        bit = bit + 1
      }
    }
    remaining = remaining - count
    word = word + 1
  }
  None
}

///|
/// The `n`-th (0-indexed) non-negative integer absent from the set, or `None`
/// if `n < 0`.
pub fn BitSet::select0(self : BitSet, n : Int32) -> Int32? {
  if n < 0 {
    return None
  }
  let mut remaining = n
  for word in 0..<self.words.length() {
    let zeros = 64 - self.words[word].popcnt()
    if remaining < zeros {
      for bit in 0..<64 {
        if (self.words[word] & bit_mask(bit)) == 0UL {
          if remaining == 0 {
            return Some((word << 6) + bit)
          }
          remaining = remaining - 1
        }
      }
    }
    remaining = remaining - zeros
  }
  Some((self.words.length() << 6) + remaining)
}

///|
/// The number of elements, not the span they cover.
pub fn BitSet::length(self : BitSet) -> Int32 {
  popcount_upto(self.words, self.words.length())
}

///|
/// Whether no bit is set.
pub fn BitSet::is_empty(self : BitSet) -> Bool {
  for word in self.words {
    if word != 0 {
      return false
    }
  }
  true
}

///|
/// The elements in increasing order.
pub fn BitSet::iter(self : BitSet) -> Iter[Int32] {
  let mut word = 0
  let mut bit = 0
  Iter::Iter(() => {
    while word < self.words.length() {
      while bit < 64 {
        if (self.words[word] & bit_mask(bit)) != 0 {
          let index = (word << 6) + bit
          bit = bit + 1
          return Some(index)
        }
        bit = bit + 1
      }
      word = word + 1
      bit = 0
    }
    None
  })
}

///|
/// The indices of the set bits, ascending.
pub fn BitSet::to_array(self : BitSet) -> Array[Int32] {
  let out : Array[Int32] = []
  for index in self.iter() {
    out.push(index)
  }
  out
}

///|
/// A new set holding the bits set in either, without touching the two.
pub fn BitSet::union(self : BitSet, other : BitSet) -> BitSet {
  let result : BitSet = { words: [], }
  for i in 0..<self.words.length() {
    result.words.push(self.words[i])
  }
  for i in 0..<other.words.length() {
    if i < result.words.length() {
      result.words[i] = result.words[i] | other.words[i]
    } else {
      result.words.push(other.words[i])
    }
  }
  result
}

///|
/// A new set holding the bits set in both.
pub fn BitSet::intersection(self : BitSet, other : BitSet) -> BitSet {
  let result : BitSet = { words: [], }
  for i in 0..<self.words.length() {
    if i < other.words.length() {
      result.words.push(self.words[i] & other.words[i])
    } else {
      result.words.push(0)
    }
  }
  result
}

///|
/// A new set holding the bits set here and not in `other`.
pub fn BitSet::difference(self : BitSet, other : BitSet) -> BitSet {
  let result : BitSet = { words: [], }
  for i in 0..<self.words.length() {
    if i < other.words.length() {
      result.words.push(self.words[i] & (other.words[i] ^ 0xFFFFFFFFFFFFFFFF))
    } else {
      result.words.push(self.words[i])
    }
  }
  result
}

///|
/// A new set holding the bits set in exactly one of the two.
pub fn BitSet::symmetric_difference(self : BitSet, other : BitSet) -> BitSet {
  let result : BitSet = { words: [], }
  let width = if self.words.length() > other.words.length() {
    self.words.length()
  } else {
    other.words.length()
  }
  for i in 0..<width {
    let left = if i < self.words.length() { self.words[i] } else { 0 }
    let right = if i < other.words.length() { other.words[i] } else { 0 }
    result.words.push(left ^ right)
  }
  result
}

///|
/// Sets the bits `other` has, growing this set when `other` reaches further.
pub fn BitSet::union_in_place(self : BitSet, other : BitSet) -> Unit {
  for i in 0..<other.words.length() {
    if i < self.words.length() {
      self.words[i] = self.words[i] | other.words[i]
    } else {
      self.words.push(other.words[i])
    }
  }
}

///|
/// Clears the bits `other` does not have.
pub fn BitSet::intersection_in_place(self : BitSet, other : BitSet) -> Unit {
  for i in 0..<self.words.length() {
    if i < other.words.length() {
      self.words[i] = self.words[i] & other.words[i]
    } else {
      self.words[i] = 0
    }
  }
}

///|
/// Clears the bits `other` has.
pub fn BitSet::difference_in_place(self : BitSet, other : BitSet) -> Unit {
  for i in 0..<self.words.length() {
    if i < other.words.length() {
      self.words[i] = self.words[i] & (other.words[i] ^ 0xFFFFFFFFFFFFFFFF)
    }
  }
}

///|
/// Whether every bit set here is set in `other`.
pub fn BitSet::is_subset(self : BitSet, other : BitSet) -> Bool {
  for i in 0..<self.words.length() {
    let held = if i < other.words.length() { other.words[i] } else { 0 }
    if (self.words[i] & (held ^ 0xFFFFFFFFFFFFFFFF)) != 0 {
      return false
    }
  }
  true
}

///|
/// Whether every bit set in `other` is set here.
pub fn BitSet::is_superset(self : BitSet, other : BitSet) -> Bool {
  other.is_subset(self)
}

///|
/// Whether the two sets share no set bit.
pub fn BitSet::is_disjoint(self : BitSet, other : BitSet) -> Bool {
  let width = if self.words.length() < other.words.length() {
    self.words.length()
  } else {
    other.words.length()
  }
  for i in 0..<width {
    if (self.words[i] & other.words[i]) != 0 {
      return false
    }
  }
  true
}

///|
/// Clears every bit, keeping the room the words have.
pub fn BitSet::clear(self : BitSet) -> Unit {
  self.words.clear()
}

///|
/// A copy that owns its words: a change to either set is invisible to the other.
pub fn BitSet::copy(self : BitSet) -> BitSet {
  { words: self.words.copy(), }
}

///|
pub impl Eq for BitSet with fn equal(self, other) {
  self.words == other.words
}

///|
pub extend BitSet with Eq::{equal, not_equal}

///|
pub impl Show for BitSet with fn output(self, logger) {
  logger.write_string("BitSet{")
  for i, index in self.iter() {
    if i > 0 {
      logger.write_string(", ")
    }
    logger.write_string(index.to_string())
  }
  logger.write_string("}")
}

///|
pub extend BitSet with Show::{to_string, output}
