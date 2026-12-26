///| O(log N) coordinate conversions (UTF-16, Unicode char, UTF-8 byte, line)
/// over the weight-balanced B-tree [`RopeNode`].

///|
fn node_utf16_to_coords(
  node : RopeNode,
  offset : Int32,
) -> (Int32, Int32, Int32) {
  let m = node.metrics()
  if offset <= 0 {
    return (0, 0, 0)
  }
  if offset >= m.utf16 {
    return (m.chars, m.bytes, m.lines)
  }
  let mut cur = node
  let mut rem = offset
  let mut chars = 0
  let mut bytes = 0
  let mut lines = 0
  while true {
    match cur {
      Leaf(s, _) => {
        let mut i = 0
        while i < rem {
          let u = s.unsafe_get(i)
          if u == 0x000A {
            lines = lines + 1
          }
          if is_high_surrogate(u) &&
            i + 1 < s.length() &&
            is_low_surrogate(s.unsafe_get(i + 1)) {
            chars = chars + 1
            bytes = bytes + 4
            i = i + 2
          } else {
            chars = chars + 1
            bytes = bytes +
              (if u < 0x0080 { 1 } else if u < 0x0800 { 2 } else { 3 })
            i = i + 1
          }
        }
        return (chars, bytes, lines)
      }
      Branch(_, children, _) =>
        for ch in children {
          let cm = ch.metrics()
          if rem < cm.utf16 {
            cur = ch
            break
          }
          rem = rem - cm.utf16
          chars = chars + cm.chars
          bytes = bytes + cm.bytes
          lines = lines + cm.lines
        }
    }
  }
  (chars, bytes, lines)
}

///|
fn node_char_to_utf16(node : RopeNode, target_char : Int32) -> Int32 {
  let m = node.metrics()
  if target_char <= 0 {
    return 0
  }
  if target_char >= m.chars {
    return m.utf16
  }
  let mut cur = node
  let mut rem = target_char
  let mut utf16 = 0
  while true {
    match cur {
      Leaf(s, _) => {
        let mut i = 0
        let mut c = 0
        while c < rem && i < s.length() {
          let u = s.unsafe_get(i)
          if is_high_surrogate(u) &&
            i + 1 < s.length() &&
            is_low_surrogate(s.unsafe_get(i + 1)) {
            i = i + 2
          } else {
            i = i + 1
          }
          c = c + 1
        }
        return utf16 + i
      }
      Branch(_, children, _) =>
        for ch in children {
          let cm = ch.metrics()
          if rem < cm.chars {
            cur = ch
            break
          }
          rem = rem - cm.chars
          utf16 = utf16 + cm.utf16
        }
    }
  }
  utf16
}

///|
fn node_byte_to_utf16(node : RopeNode, target_byte : Int32) -> Int32 {
  let m = node.metrics()
  if target_byte <= 0 {
    return 0
  }
  if target_byte >= m.bytes {
    return m.utf16
  }
  let mut cur = node
  let mut rem = target_byte
  let mut utf16 = 0
  while true {
    match cur {
      Leaf(s, _) => {
        let mut i = 0
        let mut b = 0
        while i < s.length() {
          let u = s.unsafe_get(i)
          let (step_u, step_b) = if is_high_surrogate(u) &&
            i + 1 < s.length() &&
            is_low_surrogate(s.unsafe_get(i + 1)) {
            (2, 4)
          } else {
            (1, if u < 0x0080 { 1 } else if u < 0x0800 { 2 } else { 3 })
          }
          if b + step_b > rem {
            return utf16 + i
          }
          b = b + step_b
          i = i + step_u
          if b == rem {
            return utf16 + i
          }
        }
        return utf16 + i
      }
      Branch(_, children, _) =>
        for ch in children {
          let cm = ch.metrics()
          if rem < cm.bytes {
            cur = ch
            break
          }
          rem = rem - cm.bytes
          utf16 = utf16 + cm.utf16
        }
    }
  }
  utf16
}

///|
fn node_line_start_utf16(node : RopeNode, line : Int32) -> Int32 {
  let m = node.metrics()
  if line <= 0 {
    return 0
  }
  if line > m.lines {
    return m.utf16
  }
  let mut cur = node
  let mut rem = line
  let mut utf16 = 0
  while true {
    match cur {
      Leaf(s, _) => {
        let mut seen = 0
        for i in 0..<s.length() {
          if s.unsafe_get(i) == 0x000A {
            seen = seen + 1
            if seen == rem {
              return utf16 + i + 1
            }
          }
        }
        return utf16 + s.length()
      }
      Branch(_, children, _) =>
        for ch in children {
          let cm = ch.metrics()
          if rem <= cm.lines {
            cur = ch
            break
          }
          rem = rem - cm.lines
          utf16 = utf16 + cm.utf16
        }
    }
  }
  utf16
}
