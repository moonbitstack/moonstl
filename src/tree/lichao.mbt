///|
struct LiChaoLine {
  m : Double
  b : Double
}

///|
fn LiChaoLine::eval(self : LiChaoLine, x : Int32) -> Double {
  self.m * x.to_double() + self.b
}

///|
/// Li Chao segment tree over integer x-coordinates `[x_min, x_max]` for dynamic Convex Hull Trick.
pub struct LiChaoTree {
  x_min : Int32
  x_max : Int32
  maximize : Bool
  lines : Array[LiChaoLine?]
}

///|
pub fn LiChaoTree::new(
  x_min : Int32,
  x_max : Int32,
  maximize~ : Bool = false,
) -> LiChaoTree raise @spec.Refused {
  if x_min > x_max {
    raise @spec.Refused::Overlap
  }
  let n = x_max - x_min + 1
  { x_min, x_max, maximize, lines: Array::make(4 * n + 4, None), }
}

///|
fn LiChaoTree::better(self : LiChaoTree, a : Double, b : Double) -> Bool {
  if self.maximize {
    a > b
  } else {
    a < b
  }
}

///|
fn LiChaoTree::insert_node(
  self : LiChaoTree,
  idx : Int32,
  nl : Int32,
  nr : Int32,
  cand : LiChaoLine,
) -> Unit {
  match self.lines[idx] {
    None => self.lines[idx] = Some(cand)
    Some(cur) => {
      let mid = nl + (nr - nl) / 2
      let left_better = self.better(cand.eval(nl), cur.eval(nl))
      let mid_better = self.better(cand.eval(mid), cur.eval(mid))
      let mut best = cur
      let mut loser = cand
      if mid_better {
        best = cand
        loser = cur
      }
      self.lines[idx] = Some(best)
      if nl == nr {
        return
      }
      if left_better != mid_better {
        self.insert_node(idx * 2, nl, mid, loser)
      } else {
        self.insert_node(idx * 2 + 1, mid + 1, nr, loser)
      }
    }
  }
}

///|
fn LiChaoTree::insert_seg(
  self : LiChaoTree,
  idx : Int32,
  nl : Int32,
  nr : Int32,
  ql : Int32,
  qr : Int32,
  cand : LiChaoLine,
) -> Unit {
  if ql > nr || qr < nl {
    return
  }
  if ql <= nl && nr <= qr {
    self.insert_node(idx, nl, nr, cand)
    return
  }
  let mid = nl + (nr - nl) / 2
  self.insert_seg(idx * 2, nl, mid, ql, qr, cand)
  self.insert_seg(idx * 2 + 1, mid + 1, nr, ql, qr, cand)
}

///|
/// Adds line `y = m * x + b` across the entire domain `[x_min, x_max]`.
pub fn LiChaoTree::add_line(self : LiChaoTree, m : Double, b : Double) -> Unit {
  self.insert_node(1, self.x_min, self.x_max, { m, b, })
}

///|
/// Adds segment `y = m * x + b` restricted to `[l, r]`.
pub fn LiChaoTree::add_segment(
  self : LiChaoTree,
  l : Int32,
  r : Int32,
  m : Double,
  b : Double,
) -> Unit {
  let cl = if l < self.x_min { self.x_min } else { l }
  let cr = if r > self.x_max { self.x_max } else { r }
  if cl <= cr {
    self.insert_seg(1, self.x_min, self.x_max, cl, cr, { m, b, })
  }
}

///|
fn LiChaoTree::query_rec(
  self : LiChaoTree,
  idx : Int32,
  nl : Int32,
  nr : Int32,
  x : Int32,
) -> Double? {
  let here = match self.lines[idx] {
    Some(l) => Some(l.eval(x))
    None => None
  }
  if nl == nr {
    return here
  }
  let mid = nl + (nr - nl) / 2
  let sub = if x <= mid {
    self.query_rec(idx * 2, nl, mid, x)
  } else {
    self.query_rec(idx * 2 + 1, mid + 1, nr, x)
  }
  match (here, sub) {
    (None, None) => None
    (Some(v), None) | (None, Some(v)) => Some(v)
    (Some(a), Some(b)) => Some(if self.better(a, b) { a } else { b })
  }
}

///|
/// Queries the optimal `y` value at integer coordinate `x`.
pub fn LiChaoTree::query(self : LiChaoTree, x : Int32) -> Double? {
  if x < self.x_min || x > self.x_max {
    return None
  }
  self.query_rec(1, self.x_min, self.x_max, x)
}
