// Lazy interleaving, zipping, grouping, folding, and position adaptors over `Iter`.

///|
/// Alternates elements of the two sequences, starting with the first, and
/// drains the longer one once the shorter ends.
pub fn[T] interleave(a : Iter[T], b : Iter[T]) -> Iter[T] {
  let mut turn_a = true
  let mut done_a = false
  let mut done_b = false
  Iter::Iter(fn() {
    if done_a && done_b {
      return None
    }
    if turn_a {
      turn_a = false
      match a.next() {
        Some(x) => Some(x)
        None => {
          done_a = true
          if done_b {
            None
          } else {
            b.next()
          }
        }
      }
    } else {
      turn_a = true
      match b.next() {
        Some(x) => Some(x)
        None => {
          done_b = true
          if done_a {
            None
          } else {
            a.next()
          }
        }
      }
    }
  })
}

///|
/// Alternates elements of the two sequences and stops as soon as either one is
/// exhausted, so the result has twice the shorter length.
pub fn[T] interleave_shortest(a : Iter[T], b : Iter[T]) -> Iter[T] {
  let mut pending_a : T? = None
  let mut pending_b : T? = None
  let mut phase = 0
  Iter::Iter(() => {
    if phase == 0 {
      let left = a.next()
      let right = b.next()
      match left {
        Some(value) => pending_a = Some(value)
        None => return None
      }
      match right {
        Some(value) => pending_b = Some(value)
        None => return None
      }
      phase = 1
    }
    if phase == 1 {
      phase = 2
      return pending_a
    }
    phase = 0
    pending_b
  })
}

///|
/// Pairs elements while both sequences have them, then pairs the leftovers of
/// the longer one with the corresponding fill value.
pub fn[A, B] zip_longest(
  a : Iter[A],
  b : Iter[B],
  fill~ : A,
  fill_b~ : B,
) -> Iter[(A, B)] {
  let mut done_a = false
  let mut done_b = false
  Iter::Iter(fn() {
    if done_a && done_b {
      return None
    }
    let x = if done_a {
      None
    } else {
      match a.next() {
        Some(v) => Some(v)
        None => {
          done_a = true
          None
        }
      }
    }
    let y = if done_b {
      None
    } else {
      match b.next() {
        Some(v) => Some(v)
        None => {
          done_b = true
          None
        }
      }
    }
    if x is None && y is None {
      return None
    }
    let xv = match x {
      Some(v) => v
      None => fill
    }
    let yv = match y {
      Some(v) => v
      None => fill_b
    }
    Some((xv, yv))
  })
}

///|
/// Pairs the two sequences element by element and raises
/// `@spec.Refused::Incompatible` when their lengths differ.
///
/// Both sequences are read in full when this function is called, because the
/// check has to happen before the first pair is produced; it therefore requires
/// finite inputs.
pub fn[A, B] zip_eq(
  a : Iter[A],
  b : Iter[B],
) -> Iter[(A, B)] raise @spec.Refused {
  let left = a.to_array()
  let right = b.to_array()
  if left.length() != right.length() {
    raise @spec.Refused::Incompatible
  }
  let mut i = 0
  Iter::Iter(fn() {
    if i >= left.length() {
      return None
    }
    let pair = (left[i], right[i])
    i = i + 1
    Some(pair)
  })
}

///|
/// Groups consecutive elements that share a key, yielding each key with its
/// run. Equal keys that are not adjacent form separate groups, as in
/// `itertools.groupby`.
pub fn[T, K : Eq] group_by(
  it : Iter[T],
  key~ : (T) -> K,
) -> Iter[(K, Array[T])] {
  let mut pending : T? = None
  Iter::Iter(fn() {
    let first = match pending {
      Some(x) => {
        pending = None
        Some(x)
      }
      None => it.next()
    }
    match first {
      None => None
      Some(x) => {
        let k = key(x)
        let group : Array[T] = [x]
        let mut running = true
        while running {
          match it.next() {
            Some(y) =>
              if key(y) == k {
                group.push(y)
              } else {
                pending = Some(y)
                running = false
              }
            None => running = false
          }
        }
        Some((k, group))
      }
    }
  })
}

///|
/// Running combination: yields `acc` after folding each source element into it,
/// starting from `init`. Unlike core's `accumulate`, no initial value is
/// yielded, so an empty source yields nothing.
pub fn[A, B] scan(it : Iter[A], init~ : B, f : (B, A) -> B) -> Iter[B] {
  let mut acc = init
  Iter::Iter(fn() {
    match it.next() {
      None => None
      Some(x) => {
        acc = f(acc, x)
        Some(acc)
      }
    }
  })
}

///|
/// Folds the elements pairwise with `f`, or `None` when the sequence is empty.
pub fn[T] fold_first(it : Iter[T], f : (T, T) -> T) -> T? {
  match it.next() {
    None => None
    Some(first) => {
      let mut acc = first
      for x in it {
        acc = f(acc, x)
      }
      Some(acc)
    }
  }
}

///|
/// Folds while `f` returns `Ok`, and returns the value carried by the first
/// `Err`, or the final accumulator when the source ends.
pub fn[A, B] fold_while(
  it : Iter[A],
  init~ : B,
  f : (B, A) -> Result[B, B],
) -> B {
  let mut acc = init
  for x in it {
    match f(acc, x) {
      Ok(next) => acc = next
      Err(stop) => return stop
    }
  }
  acc
}

///|
/// Combines adjacent pairs level by level, keeping the shape of a balanced
/// reduction tree, and returns the final value. The empty sequence yields
/// `None`.
pub fn[T] tree_reduce(it : Iter[T], f : (T, T) -> T) -> T? {
  let mut level = it.to_array()
  if level.length() == 0 {
    return None
  }
  while level.length() > 1 {
    let next : Array[T] = []
    let mut i = 0
    while i + 1 < level.length() {
      next.push(f(level[i], level[i + 1]))
      i = i + 2
    }
    if i < level.length() {
      next.push(level[i])
    }
    level = next
  }
  Some(level[0])
}

///|
/// Where an element sits in a sequence that is being consumed.
#derive(Eq, Debug)
pub(all) enum Position {
  /// The sequence has exactly one element.
  Only
  /// The first of several elements.
  First
  /// Neither the first nor the last of several elements.
  Middle
  /// The last of several elements.
  Last
}

///|
pub extend Position with Eq::{equal, not_equal}

///|
pub extend Position with Debug::{to_repr}

///|
/// Pairs each element with its position, using one element of lookahead so the
/// last element can be recognised.
pub fn[T] with_position(it : Iter[T]) -> Iter[(Position, T)] {
  let mut pending : T? = None
  let mut started = false
  Iter::Iter(fn() {
    let current = match pending {
      Some(x) => {
        pending = None
        Some(x)
      }
      None => it.next()
    }
    match current {
      None => None
      Some(x) => {
        let nxt = it.next()
        let pos = if nxt is None {
          if started {
            Position::Last
          } else {
            Position::Only
          }
        } else if started {
          Position::Middle
        } else {
          Position::First
        }
        pending = nxt
        started = true
        Some((pos, x))
      }
    }
  })
}
