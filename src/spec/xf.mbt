///|
priv struct Stepper[A] {
  step : (A) -> Bool
  flush : () -> Unit
}

///|
/// Single-pass, zero-intermediate-allocation composable stream transformation.
/// Stateful stages allocate fresh state per `transduce` execution, so a single
/// `Transducer` value can be reused safely across multiple runs.
struct Transducer[A, B] {
  run : (Stepper[B]) -> Stepper[A]
}

///|
/// Passes elements through unchanged.
pub fn[T] Transducer::identity() -> Transducer[T, T] {
  { run: fn(down) { down }, }
}

///|
/// Transforms each element with `f`.
pub fn[A, B] Transducer::mapping(f : (A) -> B) -> Transducer[A, B] {
  {
    run: fn(down) { { step: fn(a) { (down.step)(f(a)) }, flush: down.flush, } },
  }
}

///|
/// Keeps only elements satisfying `pred`.
pub fn[T] Transducer::filtering(pred : (T) -> Bool) -> Transducer[T, T] {
  {
    run: fn(down) {
      {
        step: fn(x) { if pred(x) { (down.step)(x) } else { true } },
        flush: down.flush,
      }
    },
  }
}

///|
/// Maps and filters in one pass, forwarding `Some(b)` and skipping `None`.
pub fn[A, B] Transducer::filter_map(f : (A) -> B?) -> Transducer[A, B] {
  {
    run: fn(down) {
      {
        step: fn(a) {
          match f(a) {
            Some(b) => (down.step)(b)
            None => true
          }
        },
        flush: down.flush,
      }
    },
  }
}

///|
/// Forwards at most `n` elements, then stops upstream traversal.
pub fn[T] Transducer::taking(n : Int32) -> Transducer[T, T] {
  {
    run: fn(down) {
      let mut rem = n
      {
        step: fn(x) {
          if rem <= 0 {
            return false
          }
          rem = rem - 1
          let cont = (down.step)(x)
          cont && rem > 0
        },
        flush: down.flush,
      }
    },
  }
}

///|
/// Skips the first `n` elements and forwards the rest.
pub fn[T] Transducer::dropping(n : Int32) -> Transducer[T, T] {
  {
    run: fn(down) {
      let mut rem = n
      {
        step: fn(x) {
          if rem > 0 {
            rem = rem - 1
            true
          } else {
            (down.step)(x)
          }
        },
        flush: down.flush,
      }
    },
  }
}

///|
/// Forwards elements while `pred` holds, then stops upstream traversal.
pub fn[T] Transducer::take_while(pred : (T) -> Bool) -> Transducer[T, T] {
  {
    run: fn(down) {
      let mut active = true
      {
        step: fn(x) {
          if !active {
            return false
          }
          if pred(x) {
            (down.step)(x)
          } else {
            active = false
            false
          }
        },
        flush: down.flush,
      }
    },
  }
}

///|
/// Skips elements while `pred` holds, then forwards all remaining elements.
pub fn[T] Transducer::drop_while(pred : (T) -> Bool) -> Transducer[T, T] {
  {
    run: fn(down) {
      let mut dropping = true
      {
        step: fn(x) {
          if dropping {
            if pred(x) {
              true
            } else {
              dropping = false
              (down.step)(x)
            }
          } else {
            (down.step)(x)
          }
        },
        flush: down.flush,
      }
    },
  }
}

///|
/// Drops consecutive elements for which `eq(prev, cur)` is `true`.
pub fn[T] Transducer::dedup_by(eq : (T, T) -> Bool) -> Transducer[T, T] {
  {
    run: fn(down) {
      let mut prev : T? = None
      {
        step: fn(x) {
          match prev {
            Some(p) if eq(p, x) => true
            _ => {
              prev = Some(x)
              (down.step)(x)
            }
          }
        },
        flush: down.flush,
      }
    },
  }
}

///|
/// Maps each element to a `StepFold` source and flattens its elements
/// downstream, propagating early termination.
pub fn[A, B] Transducer::flat_mapping(
  f : (A) -> StepFold[B],
) -> Transducer[A, B] {
  {
    run: fn(down) {
      {
        step: fn(a) {
          let mut keep_going = true
          f(a).step_fold(fn(b) {
            let cont = (down.step)(b)
            if !cont {
              keep_going = false
            }
            cont
          })
          keep_going
        },
        flush: down.flush,
      }
    },
  }
}

///|
/// Groups elements into non-overlapping arrays of length `size`. When
/// `include_partial` is `true` (default), a trailing non-empty chunk shorter
/// than `size` is emitted on completion.
pub fn[T] Transducer::partitioning(
  size : Int32,
  include_partial~ : Bool = true,
) -> Transducer[T, Array[T]] {
  {
    run: fn(down) {
      if size <= 0 {
        return { step: fn(_) { false }, flush: down.flush, }
      }
      let mut buf : Array[T] = []
      let mut stopped = false
      {
        step: fn(x) {
          if stopped {
            return false
          }
          buf.push(x)
          if buf.length() == size {
            let chunk = buf
            buf = []
            let cont = (down.step)(chunk)
            if !cont {
              stopped = true
            }
            cont
          } else {
            true
          }
        },
        flush: fn() {
          if !stopped && include_partial && !buf.is_empty() {
            let chunk = buf
            buf = []
            ignore((down.step)(chunk))
          }
          (down.flush)()
        },
      }
    },
  }
}

///|
/// Emits overlapping sliding windows of length `size` once at least `size`
/// elements have been seen.
pub fn[T] Transducer::windowing(size : Int32) -> Transducer[T, Array[T]] {
  {
    run: fn(down) {
      if size <= 0 {
        return { step: fn(_) { false }, flush: down.flush, }
      }
      let ring : Array[T] = []
      let mut head = 0
      {
        step: fn(x) {
          if ring.length() < size {
            ring.push(x)
            if ring.length() == size {
              (down.step)(ring.copy())
            } else {
              true
            }
          } else {
            ring[head] = x
            head = (head + 1) % size
            let out : Array[T] = Array(capacity=size)
            for i in 0..<size {
              out.push(ring[(head + i) % size])
            }
            (down.step)(out)
          }
        },
        flush: down.flush,
      }
    },
  }
}

///|
/// Pairs each element with a running index starting at `start` (default `0`).
pub fn[T] Transducer::enumerating(
  start~ : Int32 = 0,
) -> Transducer[T, (Int32, T)] {
  {
    run: fn(down) {
      let mut index = start
      {
        step: fn(x) {
          let cur = index
          index = index + 1
          (down.step)((cur, x))
        },
        flush: down.flush,
      }
    },
  }
}

///|
/// Emits `sep` between consecutive elements, never before the first or after
/// the last.
pub fn[T] Transducer::interposing(sep : T) -> Transducer[T, T] {
  {
    run: fn(down) {
      let mut seen = false
      {
        step: fn(x) {
          if seen {
            if !(down.step)(sep) {
              return false
            }
          } else {
            seen = true
          }
          (down.step)(x)
        },
        flush: down.flush,
      }
    },
  }
}

///|
/// Observes each element with `f` without modifying it.
pub fn[T] Transducer::inspect(f : (T) -> Unit) -> Transducer[T, T] {
  {
    run: fn(down) {
      {
        step: fn(x) {
          f(x)
          (down.step)(x)
        },
        flush: down.flush,
      }
    },
  }
}

///|
/// Composes `self` followed by `next` in data-flow order (`self |> next`).
pub fn[A, M, B] Transducer::and_then(
  self : Transducer[A, M],
  next : Transducer[M, B],
) -> Transducer[A, B] {
  { run: fn(down) { (self.run)((next.run)(down)) }, }
}
