///|
/// Returns a clamped slice copy `buf[start:end]` as an `Array[T]`.
#alias("_[_:_]")
pub fn[T] RingBuffer::view(
  self : RingBuffer[T],
  start~ : Int32 = 0,
  end? : Int32,
) -> Array[T] {
  let lo = if start < 0 {
    0
  } else if start > self.len {
    self.len
  } else {
    start
  }
  let hi_raw = match end {
    Some(e) => e
    None => self.len
  }
  let hi = if hi_raw < lo {
    lo
  } else if hi_raw > self.len {
    self.len
  } else {
    hi_raw
  }
  let out : Array[T] = []
  for i = lo; i < hi; i = i + 1 {
    out.push(self.at(i))
  }
  out
}

///|
/// The live elements as one or two contiguous array views, in logical order:
/// the run from the head to the end of the storage, then the run that wrapped
/// around to the start. Either view may be empty. Reading both views in order
/// visits the buffer without copying it.
pub fn[T] RingBuffer::as_views(
  self : RingBuffer[T],
) -> (ArrayView[T], ArrayView[T]) {
  let slots_len = self.slots.length()
  if self.len == 0 || slots_len == 0 {
    let empty : Array[T] = []
    (empty[:], empty[:])
  } else {
    let before_wrap = slots_len - self.head
    let first = if before_wrap < self.len { before_wrap } else { self.len }
    (self.slots[self.head:self.head + first], self.slots[0:self.len - first])
  }
}

///|
/// Rotates the storage so the live elements start at index zero, which makes
/// the first of `as_views` cover the whole buffer. Subsequent pushes and pops
/// wrap again; nothing else depends on the layout.
pub fn[T] RingBuffer::linearize(self : RingBuffer[T]) -> Unit {
  if self.head == 0 || self.len == 0 {
    self.head = 0
  } else {
    let slots_len = self.slots.length()
    let next : Array[T] = []
    for i in 0..<self.len {
      next.push(self.slots[(self.head + i) % slots_len])
    }
    let fill = next[0]
    while next.length() < slots_len {
      next.push(fill)
    }
    self.slots = next
    self.head = 0
  }
}

///|
/// The elements in logical order, oldest first.
pub fn[T] RingBuffer::to_array(self : RingBuffer[T]) -> Array[T] {
  let out : Array[T] = []
  let slots_len = self.slots.length()
  for i in 0..<self.len {
    out.push(self.slots[(self.head + i) % slots_len])
  }
  out
}

///|
/// The elements from oldest to newest.
pub fn[T] RingBuffer::iter(self : RingBuffer[T]) -> Iter[T] {
  self.to_array().iter()
}

///|
/// The elements from newest to oldest.
pub fn[T] RingBuffer::rev_iter(self : RingBuffer[T]) -> Iter[T] {
  self.to_array().rev_iter()
}

///|
/// An independent buffer with the same ceiling, policy and elements. Growing
/// one afterwards does not touch the other.
pub fn[T] RingBuffer::copy(self : RingBuffer[T]) -> RingBuffer[T] {
  {
    slots: self.slots.copy(),
    head: self.head,
    len: self.len,
    capacity: self.capacity,
    overflow: self.overflow,
  }
}

///|
/// Two buffers are equal when they hold the same elements in the same order.
/// The overflow policy and the physical layout are not part of the value.
pub impl[T : Eq] Eq for RingBuffer[T] with fn equal(self, other) {
  if self.len != other.len {
    false
  } else {
    let mut same = true
    let mut i = 0
    while same && i < self.len {
      if self.get(i) != other.get(i) {
        same = false
      }
      i = i + 1
    }
    same
  }
}

///|
pub extend RingBuffer with Eq::{equal, not_equal}

///|
/// Hashes the elements in logical order, so equal buffers hash alike whatever
/// their storage layout.
pub impl[T : Hash] Hash for RingBuffer[T] with fn hash_combine(self, hasher) {
  Hash::hash_combine(self.len, hasher)
  for i in 0..<self.len {
    Hash::hash_combine(self.at(i), hasher)
  }
}

///|
pub extend RingBuffer with Hash::{hash, hash_combine}

///|
pub impl[T : Show] Show for RingBuffer[T] with fn output(self, logger) {
  logger.write_string("RingBuffer[")
  show_items(self.to_array(), logger)
  logger.write_string("]")
}

///|
pub extend RingBuffer with Show::{output, to_string}

///|
pub impl[T : Debug] Debug for RingBuffer[T] with fn to_repr(self) {
  Repr::ctor("RingBuffer", [(None, Repr::array(debug_items(self.to_array())))])
}

///|
pub extend RingBuffer with Debug::{to_repr}
