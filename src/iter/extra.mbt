///|
/// Zero-array-allocation overlapping pairs: `(x0, x1), (x1, x2), ...`.
/// Mirrors Python `itertools.pairwise` / Rust `itertools::tuple_windows`.
pub fn[T] pairwise(it : Iter[T]) -> Iter[(T, T)] {
  let mut prev : T? = None
  let mut started = false
  Iter::Iter(fn() {
    if !started {
      started = true
      prev = it.next()
    }
    match prev {
      None => None
      Some(a) =>
        match it.next() {
          None => {
            prev = None
            None
          }
          Some(b) => {
            prev = Some(b)
            Some((a, b))
          }
        }
    }
  })
}

///|
/// Zero-array-allocation overlapping 3-tuples: `(x0, x1, x2), (x1, x2, x3), ...`.
pub fn[T] tuple_windows_3(it : Iter[T]) -> Iter[(T, T, T)] {
  let mut a : T? = None
  let mut b : T? = None
  let mut started = false
  Iter::Iter(fn() {
    if !started {
      started = true
      a = it.next()
      b = it.next()
    }
    match (a, b) {
      (Some(x), Some(y)) =>
        match it.next() {
          Some(z) => {
            a = Some(y)
            b = Some(z)
            Some((x, y, z))
          }
          None => {
            a = None
            b = None
            None
          }
        }
      _ => None
    }
  })
}

///|
/// Yields every `step`-th element starting at index 0.
/// A non-positive `step` yields nothing.
pub fn[T] step_by(it : Iter[T], step : Int32) -> Iter[T] {
  let mut first = true
  Iter::Iter(fn() {
    if step <= 0 {
      return None
    }
    if first {
      first = false
      return it.next()
    }
    let mut i : Int32 = 1
    while i < step {
      if it.next() is None {
        return None
      }
      i = i + 1
    }
    it.next()
  })
}

///|
/// Slice an iterator lazily, like Python `itertools.islice(it, start, stop, step)`.
/// `stop = None` runs until exhaustion.
pub fn[T] islice(
  it : Iter[T],
  start~ : Int32 = 0,
  stop~ : Int32? = None,
  step~ : Int32 = 1,
) -> Iter[T] {
  let s = if start < 0 { 0 } else { start }
  let mut idx : Int32 = 0
  let mut skipped_start = false
  Iter::Iter(fn() {
    if step <= 0 {
      return None
    }
    if !skipped_start {
      skipped_start = true
      while idx < s {
        if it.next() is None {
          return None
        }
        idx = idx + 1
      }
    } else {
      let mut k : Int32 = 1
      while k < step {
        if it.next() is None {
          return None
        }
        idx = idx + 1
        k = k + 1
      }
    }
    match stop {
      Some(end) if idx >= end => None
      _ => {
        let v = it.next()
        idx = idx + 1
        v
      }
    }
  })
}

///|
/// Lazily merges `iters` (each assumed sorted according to `cmp`) into one
/// sorted sequence using a binary min-heap over the stream heads.
pub fn[T] kmerge_by(
  iters : ArrayView[Iter[T]],
  cmp~ : (T, T) -> Int32,
) -> Iter[T] {
  let heap : Array[(T, Int32)] = []
  let sources : Array[Iter[T]] = iters.to_owned()
  let mut initialized = false

  fn sift_up(h : Array[(T, Int32)], start_idx : Int32) -> Unit {
    let mut idx = start_idx
    while idx > 0 {
      let parent = (idx - 1) / 2
      if cmp(h[idx].0, h[parent].0) < 0 {
        let tmp = h[idx]
        h[idx] = h[parent]
        h[parent] = tmp
        idx = parent
      } else {
        break
      }
    }
  }

  fn sift_down(h : Array[(T, Int32)], start_idx : Int32) -> Unit {
    let n = h.length()
    let mut idx = start_idx
    while true {
      let left = 2 * idx + 1
      let right = left + 1
      let mut best = idx
      if left < n && cmp(h[left].0, h[best].0) < 0 {
        best = left
      }
      if right < n && cmp(h[right].0, h[best].0) < 0 {
        best = right
      }
      if best == idx {
        break
      }
      let tmp = h[idx]
      h[idx] = h[best]
      h[best] = tmp
      idx = best
    }
  }

  Iter::Iter(fn() {
    if !initialized {
      initialized = true
      for i in 0..<sources.length() {
        match sources[i].next() {
          Some(v) => {
            heap.push((v, i))
            sift_up(heap, heap.length() - 1)
          }
          None => ()
        }
      }
    }
    if heap.is_empty() {
      return None
    }
    let (top_val, src_idx) = heap[0]
    match sources[src_idx].next() {
      Some(next_val) => {
        heap[0] = (next_val, src_idx)
        sift_down(heap, 0)
      }
      None => {
        let last = heap.pop().unwrap()
        if !heap.is_empty() {
          heap[0] = last
          sift_down(heap, 0)
        }
      }
    }
    Some(top_val)
  })
}

///|
/// Lazily merges sorted `Iter[T]` sequences in ascending `Compare` order.
pub fn[T : Compare] kmerge(iters : ArrayView[Iter[T]]) -> Iter[T] {
  kmerge_by(iters, cmp=fn(a, b) { a.compare(b) })
}

///|
/// Run-length encoding of consecutive equal elements: `(count, value)`.
/// Mirrors Rust `itertools::dedup_with_count`.
pub fn[T : Eq] dedup_with_count(it : Iter[T]) -> Iter[(Int32, T)] {
  let mut pending : T? = None
  let mut exhausted = false
  Iter::Iter(fn() {
    if exhausted {
      return None
    }
    let first = match pending {
      Some(v) => {
        pending = None
        Some(v)
      }
      None => it.next()
    }
    match first {
      None => {
        exhausted = true
        None
      }
      Some(cur) => {
        let mut count : Int32 = 1
        while true {
          match it.next() {
            Some(nxt) =>
              if nxt == cur {
                count = count + 1
              } else {
                pending = Some(nxt)
                break
              }
            None => {
              exhausted = true
              break
            }
          }
        }
        Some((count, cur))
      }
    }
  })
}

///|
/// Stateful generator from an initial seed: `step(state)` returns
/// `Some((value, next_state))` or `None` to terminate.
pub fn[S, T] unfold(init : S, step : (S) -> (T, S)?) -> Iter[T] {
  let mut state = init
  let mut done = false
  Iter::Iter(fn() {
    if done {
      return None
    }
    match step(state) {
      Some((val, next_state)) => {
        state = next_state
        Some(val)
      }
      None => {
        done = true
        None
      }
    }
  })
}

///|
/// Short-circuiting fallible fold over an `Iter[A]`.
pub fn[A, B, E] try_fold(
  it : Iter[A],
  init~ : B,
  f : (B, A) -> Result[B, E],
) -> Result[B, E] {
  let mut acc = init
  for x in it {
    match f(acc, x) {
      Ok(next) => acc = next
      Err(e) => return Err(e)
    }
  }
  Ok(acc)
}

///|
/// Keeps only `Ok(v)` values from an iterator of `Result[T, E]`.
pub fn[T, E] filter_ok(it : Iter[Result[T, E]]) -> Iter[T] {
  Iter::Iter(fn() {
    while true {
      match it.next() {
        Some(Ok(v)) => return Some(v)
        Some(Err(_)) => ()
        None => return None
      }
    }
    None
  })
}

///|
/// Flattens `Ok(inner)` sequences while short-circuiting on the first `Err(e)`.
pub fn[T, E] flatten_ok(it : Iter[Result[Iter[T], E]]) -> Iter[Result[T, E]] {
  let mut cur : Iter[T]? = None
  let mut failed = false
  Iter::Iter(fn() {
    if failed {
      return None
    }
    while true {
      match cur {
        Some(sub) =>
          match sub.next() {
            Some(v) => return Some(Ok(v))
            None => cur = None
          }
        None =>
          match it.next() {
            Some(Ok(sub)) => cur = Some(sub)
            Some(Err(e)) => {
              failed = true
              return Some(Err(e))
            }
            None => return None
          }
      }
    }
    None
  })
}

///|
/// Convenience wrapper around `Product::new(pools).iter()`.
pub fn[T] cartesian_product(pools : ArrayView[ArrayView[T]]) -> Iter[Array[T]] {
  Product::new(pools).iter()
}

///|
/// Keeps elements from `data` whose corresponding entry in `selectors` is `true`,
/// stopping when either iterator is exhausted (Python `itertools.compress`).
pub fn[T] compress(data : Iter[T], selectors : Iter[Bool]) -> Iter[T] {
  Iter::Iter(fn() {
    while true {
      match (data.next(), selectors.next()) {
        (Some(d), Some(keep)) => if keep { return Some(d) }
        _ => return None
      }
    }
    None
  })
}

///|
/// Alias of `chunks`, mirroring Python 3.12+ `itertools.batched`.
pub fn[T] batched(it : Iter[T], size : Int32) -> Iter[Array[T]] {
  chunks(it, size)
}

///|
pub fn[T] Permutations::step_fold(
  self : Permutations[T],
  visit : (Array[T]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] Permutations::steps(
  self : Permutations[T],
) -> @spec.StepFold[Array[T]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] Combinations::step_fold(
  self : Combinations[T],
  visit : (Array[T]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] Combinations::steps(
  self : Combinations[T],
) -> @spec.StepFold[Array[T]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] CombinationsWithReplacement::step_fold(
  self : CombinationsWithReplacement[T],
  visit : (Array[T]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] CombinationsWithReplacement::steps(
  self : CombinationsWithReplacement[T],
) -> @spec.StepFold[Array[T]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] Product::step_fold(
  self : Product[T],
  visit : (Array[T]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] Product::steps(self : Product[T]) -> @spec.StepFold[Array[T]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] Powerset::step_fold(
  self : Powerset[T],
  visit : (Array[T]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] Powerset::steps(self : Powerset[T]) -> @spec.StepFold[Array[T]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn GrayCode::step_fold(
  self : GrayCode,
  visit : (Array[Bool]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn GrayCode::steps(self : GrayCode) -> @spec.StepFold[Array[Bool]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] Peekable::step_fold(self : Peekable[T], visit : (T) -> Bool) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] Peekable::steps(self : Peekable[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] MultiPeek::step_fold(
  self : MultiPeek[T],
  visit : (T) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] MultiPeek::steps(self : MultiPeek[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}
