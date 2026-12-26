///| Flattened dense DFA transition compiler and leftmost-first / leftmost-longest
/// match finders for [`AhoCorasick`].

///|
const DFA_MAX_CELLS : Int32 = 262144

///|
fn AhoCorasick::compile_dfa(
  self : AhoCorasick,
  bfs_order : Array[Int32],
) -> Unit {
  let state_count = self.children.length()
  let classes : Map[Int32, Int32] = Map([])
  let mut width = 1
  for node in 0..<state_count {
    for edge in self.children[node] {
      let code = edge.0
      if !classes.contains(code) {
        classes.set(code, width)
        width = width + 1
      }
    }
  }
  if state_count == 0 || state_count > DFA_MAX_CELLS / width {
    self.dfa_ready = false
    self.dfa_width = 0
    self.dfa_classes = Map([])
    self.dfa_trans = []
    return
  }
  let trans : Array[Int32] = Array::make(state_count * width, 0)
  for edge in self.children[0] {
    let cls = classes.get(edge.0).unwrap()
    trans[cls] = edge.1
  }
  for node in bfs_order {
    let f = self.fail[node]
    let row = node * width
    let frow = f * width
    for c in 0..<width {
      trans[row + c] = trans[frow + c]
    }
    for edge in self.children[node] {
      let cls = classes.get(edge.0).unwrap()
      trans[row + cls] = edge.1
    }
  }
  self.dfa_classes = classes
  self.dfa_width = width
  self.dfa_trans = trans
  self.dfa_ready = true
}

///|
fn AhoCorasick::step_state(
  self : AhoCorasick,
  state : Int32,
  code : Int32,
) -> Int32 {
  if self.dfa_ready {
    let cls = match self.dfa_classes.get(code) {
      Some(c) => c
      None => 0
    }
    return self.dfa_trans[state * self.dfa_width + cls]
  }
  let mut cur = state
  while true {
    match self.next.get((cur, code)) {
      Some(child) => return child
      None => if cur == 0 { return 0 } else { cur = self.fail[cur] }
    }
  }
  0
}

///|
fn better_leftmost(
  kind : MatchKind,
  cur : (Int32, Int32, Int32),
  cand : (Int32, Int32, Int32),
) -> Bool {
  // Tuple is (start, length, pattern_id).
  if cand.0 != cur.0 {
    return cand.0 < cur.0
  }
  match kind {
    LeftmostLongest =>
      if cand.1 != cur.1 {
        cand.1 > cur.1
      } else {
        cand.2 < cur.2
      }
    LeftmostFirst | Standard => cand.2 < cur.2
  }
}

///|
fn AhoCorasick::scan_from(
  self : AhoCorasick,
  text : StringView,
  from : Int32,
) -> (Int32, Int32)? {
  let n = text.length()
  if from > n {
    return None
  }
  let mut best : (Int32, Int32, Int32)? = None
  let mut state = 0
  let mut pos = from
  let check_node = fn(node_id : Int32, end_pos : Int32) -> Unit {
    let mut cur_node = if self.out_head[node_id] >= 0 {
      node_id
    } else {
      self.dict[node_id]
    }
    while cur_node >= 0 {
      let mut pid = self.out_head[cur_node]
      while pid >= 0 {
        let plen = self.lengths[pid]
        let start = end_pos - plen
        if start >= from {
          let cand = (start, plen, pid)
          match best {
            None => best = Some(cand)
            Some(cur) =>
              if better_leftmost(self.kind, cur, cand) {
                best = Some(cand)
              }
          }
        }
        pid = self.out_next[pid]
      }
      cur_node = self.dict[cur_node]
    }
  }
  check_node(0, from)
  match self.kind {
    Standard =>
      match best {
        Some((s, _, pid)) => return Some((pid, s))
        None => ()
      }
    _ => ()
  }
  while pos < n {
    state = self.step_state(state, key_at(text, pos))
    pos = pos + 1
    check_node(state, pos)
    match best {
      Some((b_start, _, b_pid)) =>
        match self.kind {
          Standard => return Some((b_pid, b_start))
          LeftmostFirst | LeftmostLongest =>
            if pos - self.max_pat_len > b_start {
              return Some((b_pid, b_start))
            }
        }
      None => ()
    }
  }
  match best {
    Some((b_start, _, b_pid)) => Some((b_pid, b_start))
    None => None
  }
}

///|
/// Returns the first `(pattern_index, start_offset)` in `text` honoring the
/// configured [`MatchKind`] (`Standard`, `LeftmostFirst`, or `LeftmostLongest`).
pub fn AhoCorasick::find_leftmost(
  self : AhoCorasick,
  text : StringView,
) -> (Int32, Int32)? {
  if !self.built {
    self.build()
  }
  self.scan_from(text, 0)
}

///|
/// Returns all non-overlapping `(pattern_index, start_offset)` matches in
/// `text`, advancing past the end of each matched span.
pub fn AhoCorasick::find_non_overlapping(
  self : AhoCorasick,
  text : StringView,
) -> Array[(Int32, Int32)] {
  if !self.built {
    self.build()
  }
  let out : Array[(Int32, Int32)] = []
  let n = text.length()
  let mut cursor = 0
  while cursor <= n {
    match self.scan_from(text, cursor) {
      None => break
      Some((pid, start)) => {
        out.push((pid, start))
        let plen = self.lengths[pid]
        let next = start + plen
        cursor = if next > cursor { next } else { cursor + 1 }
      }
    }
  }
  out
}
