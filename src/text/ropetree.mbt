///| Weight-balanced B-tree rope node engine with O(log N) split/concat/edit and
/// 4-coordinate indexing (UTF-16 units, Unicode chars, UTF-8 bytes, lines).

///|
const ROPE_MAX_LEAF : Int32 = 256

///|
const ROPE_MAX_BRANCH : Int32 = 16

///|
priv struct Metrics {
  utf16 : Int32
  chars : Int32
  bytes : Int32
  lines : Int32
}

///|
fn Metrics::zero() -> Metrics {
  { utf16: 0, chars: 0, bytes: 0, lines: 0, }
}

///|
fn Metrics::add(self : Metrics, other : Metrics) -> Metrics {
  {
    utf16: self.utf16 + other.utf16,
    chars: self.chars + other.chars,
    bytes: self.bytes + other.bytes,
    lines: self.lines + other.lines,
  }
}

///|
fn measure_view(view : StringView) -> Metrics {
  let n = view.length()
  let mut chars = 0
  let mut bytes = 0
  let mut lines = 0
  let mut i = 0
  while i < n {
    let u = view.unsafe_get(i)
    if u == 0x000A {
      lines = lines + 1
    }
    if is_high_surrogate(u) &&
      i + 1 < n &&
      is_low_surrogate(view.unsafe_get(i + 1)) {
      chars = chars + 1
      bytes = bytes + 4
      i = i + 2
    } else {
      chars = chars + 1
      bytes = bytes + (if u < 0x0080 { 1 } else if u < 0x0800 { 2 } else { 3 })
      i = i + 1
    }
  }
  { utf16: n, chars, bytes, lines, }
}

///|
priv enum RopeNode {
  Leaf(String, Metrics)
  Branch(Int32, Array[RopeNode], Metrics)
}

///|
fn RopeNode::empty() -> RopeNode {
  Leaf("", Metrics::zero())
}

///|
fn RopeNode::metrics(self : RopeNode) -> Metrics {
  match self {
    Leaf(_, m) => m
    Branch(_, _, m) => m
  }
}

///|
fn RopeNode::height(self : RopeNode) -> Int32 {
  match self {
    Leaf(_, _) => 0
    Branch(h, _, _) => h
  }
}

///|
fn RopeNode::is_empty(self : RopeNode) -> Bool {
  self.metrics().utf16 == 0
}

///|
fn make_leaf(s : String) -> RopeNode {
  Leaf(s, measure_view(s[:]))
}

///|
fn make_branch(height : Int32, children : Array[RopeNode]) -> RopeNode {
  let mut m = Metrics::zero()
  for ch in children {
    m = m.add(ch.metrics())
  }
  Branch(height, children, m)
}

///|
fn wrap_children(height : Int32, children : Array[RopeNode]) -> Array[RopeNode] {
  let len = children.length()
  if len <= ROPE_MAX_BRANCH {
    return [make_branch(height, children)]
  }
  let mid = len / 2
  let left : Array[RopeNode] = []
  let right : Array[RopeNode] = []
  for i in 0..<mid {
    left.push(children[i])
  }
  for i in mid..<len {
    right.push(children[i])
  }
  [make_branch(height, left), make_branch(height, right)]
}

///|
fn concat_balanced(a : RopeNode, b : RopeNode) -> Array[RopeNode] {
  let ha = a.height()
  let hb = b.height()
  if ha == hb {
    match (a, b) {
      (Leaf(sa, _), Leaf(sb, _)) =>
        if sa.length() + sb.length() <= ROPE_MAX_LEAF {
          [make_leaf(sa + sb)]
        } else {
          [a, b]
        }
      (Branch(_, ca, _), Branch(_, cb, _)) => {
        let merged = ca.copy()
        for ch in cb {
          merged.push(ch)
        }
        wrap_children(ha, merged)
      }
      _ => [a, b]
    }
  } else if ha > hb {
    match a {
      Branch(_, ca, _) => {
        let last = ca.length() - 1
        let sub = concat_balanced(ca[last], b)
        let next : Array[RopeNode] = []
        for i in 0..<last {
          next.push(ca[i])
        }
        for s in sub {
          next.push(s)
        }
        wrap_children(ha, next)
      }
      Leaf(_, _) => [a, b]
    }
  } else {
    match b {
      Branch(_, cb, _) => {
        let sub = concat_balanced(a, cb[0])
        let next : Array[RopeNode] = []
        for s in sub {
          next.push(s)
        }
        for i in 1..<cb.length() {
          next.push(cb[i])
        }
        wrap_children(hb, next)
      }
      Leaf(_, _) => [a, b]
    }
  }
}

///|
fn node_concat(a : RopeNode, b : RopeNode) -> RopeNode {
  if a.is_empty() {
    return b
  }
  if b.is_empty() {
    return a
  }
  let res = concat_balanced(a, b)
  if res.length() == 1 {
    res[0]
  } else {
    make_branch(res[0].height() + 1, res)
  }
}

///|
fn node_from_view(view : StringView) -> RopeNode {
  let n = view.length()
  if n == 0 {
    return RopeNode::empty()
  }
  if n <= ROPE_MAX_LEAF {
    return make_leaf(view.to_owned())
  }
  let mut level : Array[RopeNode] = []
  let mut pos = 0
  while pos < n {
    let mut end = pos + ROPE_MAX_LEAF
    if end > n {
      end = n
    } else if end < n && splits_pair(view, end) {
      end = end - 1
    }
    if end <= pos {
      end = pos + 1
    }
    level.push(make_leaf(view[pos:end].to_owned()))
    pos = end
  }
  let mut height = 0
  while level.length() > 1 {
    height = height + 1
    let next : Array[RopeNode] = []
    let mut i = 0
    while i < level.length() {
      let mut stop = i + ROPE_MAX_BRANCH
      if stop > level.length() {
        stop = level.length()
      }
      let group : Array[RopeNode] = []
      for j in i..<stop {
        group.push(level[j])
      }
      next.push(make_branch(height, group))
      i = stop
    }
    level = next
  }
  level[0]
}

///|
fn slice_children(
  height : Int32,
  children : Array[RopeNode],
  start : Int32,
  end : Int32,
) -> RopeNode {
  let count = end - start
  if count <= 0 {
    return RopeNode::empty()
  }
  if count == 1 {
    return children[start]
  }
  let sub : Array[RopeNode] = []
  for i in start..<end {
    sub.push(children[i])
  }
  make_branch(height, sub)
}

///|
fn node_split_utf16(node : RopeNode, offset : Int32) -> (RopeNode, RopeNode) {
  let total = node.metrics().utf16
  if offset <= 0 {
    return (RopeNode::empty(), node)
  }
  if offset >= total {
    return (node, RopeNode::empty())
  }
  match node {
    Leaf(s, _) =>
      (make_leaf(s[:offset].to_owned()), make_leaf(s[offset:].to_owned()))
    Branch(h, children, _) => {
      let mut acc = 0
      let mut idx = 0
      while idx < children.length() {
        let len = children[idx].metrics().utf16
        if acc + len > offset {
          break
        }
        acc = acc + len
        idx = idx + 1
      }
      let (cl, cr) = node_split_utf16(children[idx], offset - acc)
      let left_part = slice_children(h, children, 0, idx)
      let right_part = slice_children(h, children, idx + 1, children.length())
      (node_concat(left_part, cl), node_concat(cr, right_part))
    }
  }
}

///|
fn node_char_at(node : RopeNode, offset : Int32) -> Char? {
  if offset < 0 || offset >= node.metrics().utf16 {
    return None
  }
  let mut cur = node
  let mut rem = offset
  while true {
    match cur {
      Leaf(s, _) => return s.get_char(rem)
      Branch(_, children, _) => {
        let mut found = false
        for ch in children {
          let len = ch.metrics().utf16
          if rem < len {
            cur = ch
            found = true
            break
          }
          rem = rem - len
        }
        if !found {
          return None
        }
      }
    }
  }
  None
}

///|
fn node_collect_leaves(node : RopeNode, out : Array[String]) -> Unit {
  match node {
    Leaf(s, _) => if s.length() > 0 { out.push(s) }
    Branch(_, children, _) =>
      for ch in children {
        node_collect_leaves(ch, out)
      }
  }
}

///|
fn node_write_to(node : RopeNode, out : StringBuilder) -> Unit {
  match node {
    Leaf(s, _) => out.write_string(s)
    Branch(_, children, _) =>
      for ch in children {
        node_write_to(ch, out)
      }
  }
}

///|
fn node_write_slice(
  node : RopeNode,
  node_start : Int32,
  from : Int32,
  to : Int32,
  out : StringBuilder,
) -> Unit {
  let node_end = node_start + node.metrics().utf16
  if node_end <= from || node_start >= to {
    return
  }
  match node {
    Leaf(s, _) => {
      let lo = if from > node_start { from - node_start } else { 0 }
      let hi = if to < node_end { to - node_start } else { s.length() }
      out.write_string(s[lo:hi].to_owned())
    }
    Branch(_, children, _) => {
      let mut pos = node_start
      for ch in children {
        node_write_slice(ch, pos, from, to, out)
        pos = pos + ch.metrics().utf16
      }
    }
  }
}
