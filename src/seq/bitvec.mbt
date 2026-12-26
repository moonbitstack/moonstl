// The bit containers share one representation: an array of 64-bit words with
// the low bit of word 0 as bit 0.

///|
/// The word a bit lives in.
fn word_of(index : Int32) -> Int32 {
  index >> 6
}

///|
/// The mask of one bit inside its word.
fn bit_mask(index : Int32) -> UInt64 {
  let one : UInt64 = 1
  one << (index & 63)
}

///|
/// How many set bits the words hold below `limit`, a count of words.
fn popcount_upto(words : Array[UInt64], limit : Int32) -> Int32 {
  let mut total = 0
  let stop = if limit > words.length() { words.length() } else { limit }
  for i in 0..<stop {
    total = total + words[i].popcnt()
  }
  total
}

///|
fn BitVec::mask_tail(self : BitVec) -> Unit {
  let keep = words_for(self.bits)
  while self.words.length() > keep {
    let _ = self.words.pop()
  }
  if self.bits % 64 != 0 && keep > 0 {
    let mask = bit_mask(self.bits) - 1UL
    self.words[keep - 1] = self.words[keep - 1] & mask
  }
}

///|
/// A vector of bits with a length: bit `i` lives in word `i / 64` at bit
/// `i % 64`, and the bits past the length are always zero.
///
/// ```mbt check
/// test {
///   let bits : @seq.BitVec = @seq.BitVec::new()
///   bits.push(true)
///   bits.push(false)
///   bits.push(true)
///   @test.assert_eq(bits.length(), 3)
///   @test.assert_eq(bits.get(2), Some(true))
///   @test.assert_eq(bits.count_ones(), 2)
/// }
/// ```
pub struct BitVec {
  words : Array[UInt64]
  mut bits : Int32
}

///|
/// An empty bit vector with room for `capacity` bits.
pub fn BitVec::new(capacity~ : Int32 = 0) -> BitVec {
  let words : Array[UInt64] = []
  if capacity > 0 {
    words.reserve_capacity(words_for(capacity))
  }
  { words, bits: 0, }
}

///|
/// Appends one bit at the end.
pub fn BitVec::push(self : BitVec, value : Bool) -> Unit {
  if self.bits % 64 == 0 {
    self.words.push(0)
  }
  let word = word_of(self.bits)
  let mask = bit_mask(self.bits)
  if value {
    self.words[word] = self.words[word] | mask
  } else {
    self.words[word] = self.words[word] & (mask ^ 0xFFFFFFFFFFFFFFFF)
  }
  self.bits = self.bits + 1
}

///|
/// Removes the last bit and returns it, or `None` when the vector is empty.
pub fn BitVec::pop(self : BitVec) -> Bool? {
  if self.bits == 0 {
    return None
  }
  self.bits = self.bits - 1
  let word = word_of(self.bits)
  let mask = bit_mask(self.bits)
  let value = (self.words[word] & mask) != 0
  if self.bits % 64 == 0 {
    let _ = self.words.pop()
  }
  Some(value)
}

///|
/// The bit at `index`, or `None` past the last bit.
pub fn BitVec::get(self : BitVec, index : Int32) -> Bool? {
  if index < 0 || index >= self.bits {
    None
  } else {
    Some((self.words[word_of(index)] & bit_mask(index)) != 0)
  }
}

///|
/// The bit at `index`; aborts past the last bit, as an array does.
#callsite(autofill(loc))
pub fn BitVec::at(self : BitVec, index : Int32, loc~ : SourceLoc) -> Bool {
  match self.get(index) {
    Some(value) => value
    None => abort("\{loc}: moonstl: a bit index outside the vector")
  }
}

///|
/// Indexing operator alias for `BitVec::at`.
#alias("_[_]")
pub fn BitVec::index(self : BitVec, index : Int32) -> Bool {
  self.at(index)
}

///|
/// Sets a bit that is already inside the length. Growing is `resize`, so a
/// write cannot silently change how long the vector is.
#alias("_[_]=_")
pub fn BitVec::set(self : BitVec, index : Int32, value : Bool) -> Unit {
  self.set_at(index, value)
}

///|
/// Sets a bit at `index`, aborting with callsite location when out of range.
#callsite(autofill(loc))
pub fn BitVec::set_at(
  self : BitVec,
  index : Int32,
  value : Bool,
  loc~ : SourceLoc,
) -> Unit {
  if index < 0 || index >= self.bits {
    abort("\{loc}: moonstl: a bit index outside the vector")
  }
  let word = word_of(index)
  let mask = bit_mask(index)
  if value {
    self.words[word] = self.words[word] | mask
  } else {
    self.words[word] = self.words[word] & (mask ^ 0xFFFFFFFFFFFFFFFF)
  }
}

///|
/// How many bits the vector holds.
pub fn BitVec::length(self : BitVec) -> Int32 {
  self.bits
}

///|
/// Whether the vector holds no bit.
pub fn BitVec::is_empty(self : BitVec) -> Bool {
  self.bits == 0
}

///|
/// How many of the bits are set.
pub fn BitVec::count_ones(self : BitVec) -> Int32 {
  popcount_upto(self.words, self.words.length())
}

///|
/// Grows with zeroes or cuts the length; the bits past the new length are
/// cleared, so a `count_ones` afterwards never counts them.
pub fn BitVec::resize(self : BitVec, length : Int32) -> Unit {
  if length < 0 {
    return
  }
  if length > self.bits {
    while self.words.length() < words_for(length) {
      self.words.push(0)
    }
    self.bits = length
    return
  }
  self.bits = length
  self.mask_tail()
}

///|
/// The bits from the first to the last.
pub fn BitVec::iter(self : BitVec) -> Iter[Bool] {
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= self.bits {
      None
    } else {
      let value = (self.words[word_of(cursor)] & bit_mask(cursor)) != 0
      cursor = cursor + 1
      Some(value)
    }
  })
}

///|
/// The words themselves, so a caller can hash or compare a run of bits without
/// walking them one at a time.
pub fn BitVec::blocks(self : BitVec) -> ArrayView[UInt64] {
  self.words[:]
}

///|
/// Removes every bit, keeping the room the words have.
pub fn BitVec::clear(self : BitVec) -> Unit {
  self.words.clear()
  self.bits = 0
}

///|
/// A copy that owns its words: a change to either vector is invisible to the other.
pub fn BitVec::copy(self : BitVec) -> BitVec {
  { words: self.words.copy(), bits: self.bits, }
}

///|
pub impl Eq for BitVec with fn equal(self, other) {
  self.bits == other.bits && self.words == other.words
}

///|
pub extend BitVec with Eq::{equal, not_equal}

///|
pub impl Show for BitVec with fn output(self, logger) {
  logger.write_string("BitVec[")
  for i, value in self.iter() {
    if i > 0 {
      logger.write_string(", ")
    }
    logger.write_string(if value { "1" } else { "0" })
  }
  logger.write_string("]")
}

///|
pub extend BitVec with Show::{to_string, output}
