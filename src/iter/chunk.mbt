// Lazy chunking, windowing, buffering, and generator adaptors over `Iter`.

///|
/// Splits a sequence into consecutive arrays of at most `size` elements; the
/// last one may be shorter. A non-positive size yields nothing.
pub fn[T] chunks(it : Iter[T], size : Int32) -> Iter[Array[T]] {
  let mut exhausted = false
  Iter::Iter(fn() {
    if exhausted || size <= 0 {
      return None
    }
    let chunk : Array[T] = []
    let mut i = 0
    while i < size {
      match it.next() {
        Some(x) => chunk.push(x)
        None => {
          exhausted = true
          break
        }
      }
      i = i + 1
    }
    if chunk.length() == 0 {
      None
    } else {
      Some(chunk)
    }
  })
}

///|
/// Splits a sequence into runs in which each adjacent pair satisfies `same`.
pub fn[T] chunk_by(it : Iter[T], same : (T, T) -> Bool) -> Iter[Array[T]] {
  let mut pending : T? = None
  let mut exhausted = false
  Iter::Iter(fn() {
    let first = match pending {
      Some(x) => {
        pending = None
        Some(x)
      }
      None => it.next()
    }
    match first {
      None => {
        exhausted = true
        None
      }
      Some(x) => {
        let group : Array[T] = [x]
        let mut last = x
        let mut running = !exhausted
        while running {
          match it.next() {
            Some(y) =>
              if same(last, y) {
                group.push(y)
                last = y
              } else {
                pending = Some(y)
                running = false
              }
            None => {
              exhausted = true
              running = false
            }
          }
        }
        Some(group)
      }
    }
  })
}

///|
/// Every contiguous window of `size` elements, left to right: `n - size + 1`
/// windows for a run of `n`, each overlapping the one before it by all but one
/// element. A size that is not positive, or longer than the run, yields
/// nothing.
///
/// ```mbt check
/// test {
///   let run : Array[Int32] = [1, 2, 3, 4, 5]
///   assert_eq(@iter.windows(run[:], 3).to_array(), [
///     [1, 2, 3],
///     [2, 3, 4],
///     [3, 4, 5],
///   ])
///   assert_eq(@iter.windows(run[:], 5).to_array().length(), 1)
///   assert_eq(@iter.windows(run[:], 6).to_array().length(), 0)
/// }
/// ```
pub fn[T] windows(a : ArrayView[T], size : Int32) -> Iter[Array[T]] {
  let n = a.length()
  let mut start = 0
  if size <= 0 || size > n {
    return Iter::empty()
  }
  Iter::Iter(fn() {
    if start + size > n {
      return None
    }
    let window : Array[T] = []
    let mut i = 0
    while i < size {
      window.push(a[start + i])
      i = i + 1
    }
    start = start + 1
    Some(window)
  })
}

///|
/// Every window of `size` elements taken with wraparound, starting at each
/// index: `n` windows for a run of `n`. A non-positive size or an empty run
/// yields nothing. A window longer than the run repeats elements.
pub fn[T] windows_circular(a : ArrayView[T], size : Int32) -> Iter[Array[T]] {
  let n = a.length()
  let mut start = 0
  if n == 0 || size <= 0 {
    return Iter::empty()
  }
  Iter::Iter(fn() {
    if start >= n {
      return None
    }
    let window : Array[T] = []
    let mut i = 0
    while i < size {
      window.push(a[(start + i) % n])
      i = i + 1
    }
    start = start + 1
    Some(window)
  })
}

///|
/// Yields overlapping 4-element tuples `(a, b, c, d)` lazily from `it`.
/// Sequences with fewer than 4 elements yield nothing.
pub fn[T] tuple_windows_4(it : Iter[T]) -> Iter[(T, T, T, T)] {
  let mut w0 : T? = None
  let mut w1 : T? = None
  let mut w2 : T? = None
  let mut primed = false
  Iter::Iter(fn() {
    if !primed {
      primed = true
      w0 = it.next()
      w1 = it.next()
      w2 = it.next()
    }
    match (w0, w1, w2, it.next()) {
      (Some(a), Some(b), Some(c), Some(d)) => {
        w0 = Some(b)
        w1 = Some(c)
        w2 = Some(d)
        Some((a, b, c, d))
      }
      _ => None
    }
  })
}

///|
/// Yields elements while `pred` holds, and also yields the first element for
/// which it fails, then stops.
pub fn[T] take_while_inclusive(it : Iter[T], pred : (T) -> Bool) -> Iter[T] {
  let mut done = false
  Iter::Iter(fn() {
    if done {
      return None
    }
    match it.next() {
      None => None
      Some(x) =>
        if pred(x) {
          Some(x)
        } else {
          done = true
          Some(x)
        }
    }
  })
}

///|
/// An iterator over the same elements that keeps up to `n` elements of
/// lookahead buffered, so that a source with side effects is read ahead. The
/// yielded sequence is unchanged.
pub fn[T] peek_nth(it : Iter[T], n : Int32) -> Iter[T] {
  let buf : Array[T] = []
  let mut pos = 0
  let mut exhausted = false
  let lookahead = if n < 0 { 0 } else { n + 1 }
  Iter::Iter(fn() {
    while buf.length() < pos + lookahead && !exhausted {
      match it.next() {
        Some(x) => buf.push(x)
        None => exhausted = true
      }
    }
    if pos < buf.length() {
      let x = buf[pos]
      pos = pos + 1
      if pos >= 1024 && pos * 2 >= buf.length() {
        let rest = buf[pos:].to_owned()
        buf.clear()
        let mut i = 0
        while i < rest.length() {
          buf.push(rest[i])
          i = i + 1
        }
        pos = 0
      }
      Some(x)
    } else {
      None
    }
  })
}

///|
/// Splits a sequence into two independent iterators over the same elements.
/// Elements are buffered until both iterators have passed them, so the memory
/// is proportional to how far the two consumers drift apart.
pub fn[T] tee(it : Iter[T]) -> (Iter[T], Iter[T]) {
  let buf : Array[T] = []
  let mut pos_a = 0
  let mut pos_b = 0
  let mut exhausted = false
  let source = it
  let first = Iter::Iter(fn() {
    if pos_a < buf.length() {
      let x = buf[pos_a]
      pos_a = pos_a + 1
      Some(x)
    } else if exhausted {
      None
    } else {
      match source.next() {
        Some(x) => {
          buf.push(x)
          pos_a = pos_a + 1
          Some(x)
        }
        None => {
          exhausted = true
          None
        }
      }
    }
  })
  let second = Iter::Iter(fn() {
    if pos_b < buf.length() {
      let x = buf[pos_b]
      pos_b = pos_b + 1
      Some(x)
    } else if exhausted {
      None
    } else {
      match source.next() {
        Some(x) => {
          buf.push(x)
          pos_b = pos_b + 1
          Some(x)
        }
        None => {
          exhausted = true
          None
        }
      }
    }
  })
  (first, second)
}

///|
/// Repeats a sequence forever. The elements are buffered on the first pass, so
/// the source must be finite; an empty source yields an empty iterator.
pub fn[T] cycle(it : Iter[T]) -> Iter[T] {
  let items : Array[T] = []
  let mut loaded = false
  let mut pos = 0
  Iter::Iter(fn() {
    if !loaded {
      loaded = true
      let mut running = true
      while running {
        match it.next() {
          Some(x) => items.push(x)
          None => running = false
        }
      }
    }
    if items.length() == 0 {
      None
    } else {
      let x = items[pos]
      pos = (pos + 1) % items.length()
      Some(x)
    }
  })
}

///|
/// The unbounded sequence `n, n+1, n+2, ...`.
pub fn count(n : Int32) -> Iter[Int32] {
  let mut next_value = n
  Iter::Iter(fn() {
    let x = next_value
    next_value = next_value + 1
    Some(x)
  })
}

///|
/// Yields the source elements, then pads with `f(i)` where `i` is the position
/// in the output, until the output has at least `n` elements.
pub fn[T] pad_using(it : Iter[T], n : Int32, f : (Int32) -> T) -> Iter[T] {
  let mut i = 0
  let mut exhausted = false
  Iter::Iter(fn() {
    if !exhausted {
      match it.next() {
        Some(x) => {
          i = i + 1
          return Some(x)
        }
        None => exhausted = true
      }
    }
    if i < n {
      let x = f(i)
      i = i + 1
      Some(x)
    } else {
      None
    }
  })
}
