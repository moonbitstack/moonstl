///| Myers (1999) 64-bit multi-word bit-parallel Levenshtein distance &
/// approximate substring search, plus Myers (1986) / Hirschberg linear-space
/// shortest edit script (`myers_diff`).

///|
/// One elementary operation in a minimum edit script produced by [`myers_diff`].
#derive(Eq, Debug)
pub(all) enum EditOp {
  /// Code unit `a[i]` equals `b[j]`.
  Keep(Int32, Int32)
  /// Code unit `a[i]` is deleted.
  Delete(Int32)
  /// Code unit `b[j]` is inserted.
  Insert(Int32)
}

///|
pub extend EditOp with Eq::{equal, not_equal}

///|
pub extend EditOp with Debug::{to_repr}

///|
/// Computes the exact Levenshtein edit distance between `a` and `b` using
/// Myers' 64-bit bit-parallel algorithm (multi-word block carry for `|a| > 64`).
pub fn myers_distance(a : StringView, b : StringView) -> Int32 {
  let m = a.length()
  let n = b.length()
  if m == 0 {
    return n
  }
  if n == 0 {
    return m
  }
  if m <= 64 {
    return myers_distance_u64(a, b)
  }
  myers_distance_blocks(a, b)
}

///|
fn myers_distance_u64(a : StringView, b : StringView) -> Int32 {
  let m = a.length()
  let n = b.length()
  let peq : Map[Int32, UInt64] = Map([])
  for i in 0..<m {
    let c = unit_at(a, i).to_int()
    let prev = match peq.get(c) {
      Some(v) => v
      None => 0UL
    }
    peq.set(c, prev | (1UL << i))
  }
  let mut pv : UInt64 = 0xFFFFFFFFFFFFFFFFUL
  let mut mv : UInt64 = 0UL
  let mut score = m
  let high_bit : UInt64 = 1UL << (m - 1)
  for j in 0..<n {
    let eq = match peq.get(unit_at(b, j).to_int()) {
      Some(v) => v
      None => 0UL
    }
    let xv = eq | mv
    let xh = (((eq & pv) + pv) ^ pv) | eq
    let mut ph = mv | (xh | pv).lnot()
    let mut mh = pv & xh
    if (ph & high_bit) != 0UL {
      score = score + 1
    } else if (mh & high_bit) != 0UL {
      score = score - 1
    }
    ph = (ph << 1) | 1UL
    mh = mh << 1
    pv = mh | (xv | ph).lnot()
    mv = ph & xv
  }
  score
}

///|
fn myers_distance_blocks(a : StringView, b : StringView) -> Int32 {
  let m = a.length()
  let n = b.length()
  let blocks = (m + 63) / 64
  let peq : Map[Int32, Array[UInt64]] = Map([])
  for i in 0..<m {
    let c = unit_at(a, i).to_int()
    let arr = match peq.get(c) {
      Some(v) => v
      None => {
        let fresh = Array::make(blocks, 0UL)
        peq.set(c, fresh)
        fresh
      }
    }
    arr[i >> 6] = arr[i >> 6] | (1UL << (i & 63))
  }
  let pv : Array[UInt64] = Array::make(blocks, 0xFFFFFFFFFFFFFFFFUL)
  let mv : Array[UInt64] = Array::make(blocks, 0UL)
  let last_bit : UInt64 = 1UL << ((m - 1) & 63)
  let mut score = m
  for j in 0..<n {
    let eq_opt = peq.get(unit_at(b, j).to_int())
    let mut ph_in : UInt64 = 1UL
    let mut mh_in : UInt64 = 0UL
    for blk in 0..<blocks {
      let eq = match eq_opt {
        Some(arr) => arr[blk]
        None => 0UL
      }
      let p = pv[blk]
      let mv_b = mv[blk]
      let xv = eq | mv_b
      let eq_c = eq | mh_in
      let xh = (((eq_c & p) + p) ^ p) | eq_c
      let ph = mv_b | (xh | p).lnot()
      let mh = p & xh
      let ph_out = (ph >> 63) & 1UL
      let mh_out = (mh >> 63) & 1UL
      if blk == blocks - 1 {
        if (ph & last_bit) != 0UL {
          score = score + 1
        } else if (mh & last_bit) != 0UL {
          score = score - 1
        }
      }
      let ph_s = (ph << 1) | ph_in
      let mh_s = (mh << 1) | mh_in
      pv[blk] = mh_s | (xv | ph_s).lnot()
      mv[blk] = ph_s & xv
      ph_in = ph_out
      mh_in = mh_out
    }
  }
  score
}

///|
/// Finds every ending position `(end_exclusive, distance)` in `text` where some
/// substring ending at `end_exclusive` has Levenshtein distance `<= max_dist`
/// from `pattern`, using Myers' bit-parallel semi-global recurrence.
pub fn myers_search(
  text : StringView,
  pattern : StringView,
  max_dist~ : Int32 = 1,
) -> Array[(Int32, Int32)] {
  let out : Array[(Int32, Int32)] = []
  let m = pattern.length()
  let n = text.length()
  if max_dist < 0 {
    return out
  }
  if m == 0 {
    for j in 0..<=n {
      out.push((j, 0))
    }
    return out
  }
  let blocks = (m + 63) / 64
  let peq : Map[Int32, Array[UInt64]] = Map([])
  for i in 0..<m {
    let c = unit_at(pattern, i).to_int()
    let arr = match peq.get(c) {
      Some(v) => v
      None => {
        let fresh = Array::make(blocks, 0UL)
        peq.set(c, fresh)
        fresh
      }
    }
    arr[i >> 6] = arr[i >> 6] | (1UL << (i & 63))
  }
  let pv : Array[UInt64] = Array::make(blocks, 0xFFFFFFFFFFFFFFFFUL)
  let mv : Array[UInt64] = Array::make(blocks, 0UL)
  let last_bit : UInt64 = 1UL << ((m - 1) & 63)
  let mut score = m
  if score <= max_dist {
    out.push((0, score))
  }
  for j in 0..<n {
    let eq_opt = peq.get(unit_at(text, j).to_int())
    // Semi-global search: zero horizontal cost along row 0 (`ph_in = 0`, `mh_in = 0`).
    let mut ph_in : UInt64 = 0UL
    let mut mh_in : UInt64 = 0UL
    for blk in 0..<blocks {
      let eq = match eq_opt {
        Some(arr) => arr[blk]
        None => 0UL
      }
      let p = pv[blk]
      let mv_b = mv[blk]
      let xv = eq | mv_b
      let eq_c = eq | mh_in
      let xh = (((eq_c & p) + p) ^ p) | eq_c
      let ph = mv_b | (xh | p).lnot()
      let mh = p & xh
      let ph_out = (ph >> 63) & 1UL
      let mh_out = (mh >> 63) & 1UL
      if blk == blocks - 1 {
        if (ph & last_bit) != 0UL {
          score = score + 1
        } else if (mh & last_bit) != 0UL {
          score = score - 1
        }
      }
      let ph_s = (ph << 1) | ph_in
      let mh_s = (mh << 1) | mh_in
      pv[blk] = mh_s | (xv | ph_s).lnot()
      mv[blk] = ph_s & xv
      ph_in = ph_out
      mh_in = mh_out
    }
    if score <= max_dist {
      out.push((j + 1, score))
    }
  }
  out
}

///|
fn find_middle_snake(
  a : StringView,
  a0 : Int32,
  n : Int32,
  b : StringView,
  b0 : Int32,
  m : Int32,
) -> (Int32, Int32, Int32, Int32) {
  let delta = n - m
  let odd = (delta & 1) != 0
  let max_d = (n + m + 1) / 2
  let off = max_d + 1
  let size = 2 * max_d + 3
  let vf : Array[Int32] = Array::make(size, 0)
  let vb : Array[Int32] = Array::make(size, 0)
  for d in 0..<=max_d {
    let mut k = -d
    while k <= d {
      let x_start = if k == -d || (k != d && vf[k - 1 + off] < vf[k + 1 + off]) {
        vf[k + 1 + off]
      } else {
        vf[k - 1 + off] + 1
      }
      let y_start = x_start - k
      let mut x = x_start
      let mut y = y_start
      while x < n && y < m && unit_at(a, a0 + x) == unit_at(b, b0 + y) {
        x = x + 1
        y = y + 1
      }
      vf[k + off] = x
      if odd && k >= delta - (d - 1) && k <= delta + (d - 1) {
        let k_rev = delta - k
        if vf[k + off] + vb[k_rev + off] >= n {
          return (x_start, y_start, x, y)
        }
      }
      k = k + 2
    }
    let mut kr = -d
    while kr <= d {
      let u_start = if kr == -d ||
        (kr != d && vb[kr - 1 + off] < vb[kr + 1 + off]) {
        vb[kr + 1 + off]
      } else {
        vb[kr - 1 + off] + 1
      }
      let v_start = u_start - kr
      let mut u = u_start
      let mut v = v_start
      while u < n &&
            v < m &&
            unit_at(a, a0 + n - 1 - u) == unit_at(b, b0 + m - 1 - v) {
        u = u + 1
        v = v + 1
      }
      vb[kr + off] = u
      if !odd && kr >= delta - d && kr <= delta + d {
        let kf = delta - kr
        if vf[kf + off] + vb[kr + off] >= n {
          return (n - u, m - v, n - u_start, m - v_start)
        }
      }
      kr = kr + 2
    }
  }
  (0, 0, 0, 0)
}

///|
fn myers_diff_rec(
  a : StringView,
  a0 : Int32,
  a1 : Int32,
  b : StringView,
  b0 : Int32,
  b1 : Int32,
  out : Array[EditOp],
) -> Unit {
  let mut i0 = a0
  let mut j0 = b0
  let mut i1 = a1
  let mut j1 = b1
  while i0 < i1 && j0 < j1 && unit_at(a, i0) == unit_at(b, j0) {
    out.push(Keep(i0, j0))
    i0 = i0 + 1
    j0 = j0 + 1
  }
  let suffix : Array[EditOp] = []
  while i1 > i0 && j1 > j0 && unit_at(a, i1 - 1) == unit_at(b, j1 - 1) {
    i1 = i1 - 1
    j1 = j1 - 1
    suffix.push(Keep(i1, j1))
  }
  let n = i1 - i0
  let m = j1 - j0
  if n == 0 {
    for j in j0..<j1 {
      out.push(Insert(j))
    }
  } else if m == 0 {
    for i in i0..<i1 {
      out.push(Delete(i))
    }
  } else {
    let (xs, ys, xe, ye) = find_middle_snake(a, i0, n, b, j0, m)
    myers_diff_rec(a, i0, i0 + xs, b, j0, j0 + ys, out)
    let snake_len = xe - xs
    for t in 0..<snake_len {
      out.push(Keep(i0 + xs + t, j0 + ys + t))
    }
    myers_diff_rec(a, i0 + xe, i1, b, j0 + ye, j1, out)
  }
  let mut s = suffix.length() - 1
  while s >= 0 {
    out.push(suffix[s])
    s = s - 1
  }
}

///|
/// Computes a shortest edit script transforming `a` into `b` in O(N + M) space
/// via Myers' linear-space divide-and-conquer algorithm (Hirschberg refinement).
pub fn myers_diff(a : StringView, b : StringView) -> Array[EditOp] {
  let out : Array[EditOp] = []
  myers_diff_rec(a, 0, a.length(), b, 0, b.length(), out)
  out
}
