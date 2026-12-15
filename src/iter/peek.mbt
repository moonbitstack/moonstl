///|
/// Single-element O(1) lookahead wrapper around an `Iter[T]`.
pub struct Peekable[T] {
  priv it : Iter[T]
  priv mut peeked : T?
  priv mut has_peeked : Bool
}

///|
/// Wraps `it` in a `Peekable[T]` cursor.
pub fn[T] Peekable::new(it : Iter[T]) -> Peekable[T] {
  { it, peeked: None, has_peeked: false, }
}

///|
/// Returns the next element without advancing the iterator.
pub fn[T] Peekable::peek(self : Peekable[T]) -> T? {
  if !self.has_peeked {
    self.peeked = self.it.next()
    self.has_peeked = true
  }
  self.peeked
}

///|
/// Consumes and returns the next element.
pub fn[T] Peekable::next(self : Peekable[T]) -> T? {
  if self.has_peeked {
    self.has_peeked = false
    let v = self.peeked
    self.peeked = None
    v
  } else {
    self.it.next()
  }
}

///|
/// Consumes and returns the next element only if `pred` holds on it.
pub fn[T] Peekable::next_if(self : Peekable[T], pred : (T) -> Bool) -> T? {
  match self.peek() {
    Some(v) if pred(v) => self.next()
    _ => None
  }
}

///|
/// Consumes and returns the next element only if it equals `expected`.
pub fn[T : Eq] Peekable::next_if_eq(self : Peekable[T], expected : T) -> T? {
  self.next_if(fn(v) { v == expected })
}

///|
/// Views this `Peekable[T]` as an `Iter[T]`.
pub fn[T] Peekable::iter(self : Peekable[T]) -> Iter[T] {
  Iter::Iter(fn() { self.next() })
}

///|
/// Arbitrary-depth lookahead cursor around an `Iter[T]`.
/// `peek()` advances an internal lookahead cursor; `reset_peek()` rewinds it;
/// `next()` consumes the head element and resets the lookahead cursor.
pub struct MultiPeek[T] {
  priv it : Iter[T]
  priv buf : Array[T]
  priv mut head : Int32
  priv mut peek_cursor : Int32
  priv mut exhausted : Bool
}

///|
/// Wraps `it` in a `MultiPeek[T]` cursor.
pub fn[T] MultiPeek::new(it : Iter[T]) -> MultiPeek[T] {
  { it, buf: [], head: 0, peek_cursor: 0, exhausted: false, }
}

///|
/// Peeks the next unpeeked element and advances the lookahead cursor by one.
pub fn[T] MultiPeek::peek(self : MultiPeek[T]) -> T? {
  let idx = self.head + self.peek_cursor
  while idx >= self.buf.length() && !self.exhausted {
    match self.it.next() {
      Some(x) => self.buf.push(x)
      None => self.exhausted = true
    }
  }
  if idx < self.buf.length() {
    self.peek_cursor = self.peek_cursor + 1
    Some(self.buf[idx])
  } else {
    None
  }
}

///|
/// Resets the lookahead cursor back to the next unconsumed element.
pub fn[T] MultiPeek::reset_peek(self : MultiPeek[T]) -> Unit {
  self.peek_cursor = 0
}

///|
/// Consumes and returns the next element, resetting the lookahead cursor.
pub fn[T] MultiPeek::next(self : MultiPeek[T]) -> T? {
  self.peek_cursor = 0
  if self.head < self.buf.length() {
    let x = self.buf[self.head]
    self.head = self.head + 1
    if self.head >= 256 && self.head * 2 >= self.buf.length() {
      let rest = self.buf[self.head:].to_owned()
      self.buf.clear()
      for item in rest {
        self.buf.push(item)
      }
      self.head = 0
    }
    Some(x)
  } else if self.exhausted {
    None
  } else {
    match self.it.next() {
      Some(x) => Some(x)
      None => {
        self.exhausted = true
        None
      }
    }
  }
}

///|
/// Views this `MultiPeek[T]` as an `Iter[T]`.
pub fn[T] MultiPeek::iter(self : MultiPeek[T]) -> Iter[T] {
  Iter::Iter(fn() { self.next() })
}
