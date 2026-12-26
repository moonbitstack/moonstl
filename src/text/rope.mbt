///| Weight-balanced B-tree text rope with O(log N) insert, delete, split,
/// concat, and four-coordinate indexing (UTF-16, Unicode chars, UTF-8 bytes,
/// and line numbers).

///|
/// A rope keeps its text in chunks and remembers where each chunk starts, so an
/// offset can be found without flattening the whole document. Offsets are UTF-16
/// code units, as `String` counts them, and an edit that would split a surrogate
/// pair is refused.
///
/// ```mbt check
/// test {
///   let rope : @text.Rope = @text.Rope::from_string("hello world")
///   rope.insert(5, ",")
///   assert_true(rope.to_string() == "hello, world")
///   rope.edit(start=0, end=5, "goodbye")
///   assert_true(rope.to_string() == "goodbye, world")
///   assert_true(rope.length() == 14)
/// }
/// ```
pub struct Rope {
  chunks : Array[String]
  /// `starts[i]` is the offset of chunk `i`; the last entry is the total.
  mut starts : Array[Int32]
  priv mut root : RopeNode
}

///|
/// An empty rope.
pub fn Rope::new() -> Rope {
  { chunks: [], starts: [0], root: RopeNode::empty(), }
}

///|
/// A rope holding `text` as a weight-balanced B-tree of bounded leaves.
pub fn Rope::from_string(text : StringView) -> Rope {
  { chunks: [], starts: [0], root: node_from_view(text), }
}

///|
fn Rope::from_node(root : RopeNode) -> Rope {
  { chunks: [], starts: [0], root, }
}

///|
/// The total length in UTF-16 code units, in O(1).
pub fn Rope::length(self : Rope) -> Int32 {
  self.root.metrics().utf16
}

///|
/// Alias for `length()`: total UTF-16 code units in O(1).
pub fn Rope::utf16_length(self : Rope) -> Int32 {
  self.root.metrics().utf16
}

///|
/// Total UTF-8 byte length of the document, in O(1).
pub fn Rope::byte_length(self : Rope) -> Int32 {
  self.root.metrics().bytes
}

///|
/// The number of characters rather than code units, which differs when the text
/// carries surrogate pairs. Answered in O(1) from subtree summaries.
pub fn Rope::char_length(self : Rope) -> Int32 {
  self.root.metrics().chars
}

///|
/// Current B-tree height (`0` for a single leaf).
pub fn Rope::tree_height(self : Rope) -> Int32 {
  self.root.height()
}

///|
/// Whether the rope holds no text.
pub fn Rope::is_empty(self : Rope) -> Bool {
  self.length() == 0
}

///|
/// The character at `offset`, or `None` when the offset is past the end. An
/// offset in the middle of a surrogate pair yields the pair's low half, because
/// the rope has no way to name half a character.
pub fn Rope::char_at(self : Rope, offset : Int32) -> Char? {
  node_char_at(self.root, offset)
}

///|
/// The text between two offsets, as a view that reads the chunks without
/// copying them.
pub fn Rope::slice(self : Rope, start~ : Int32, end~ : Int32) -> RopeView {
  let from = if start < 0 { 0 } else { start }
  let to = if end > self.length() { self.length() } else { end }
  if from >= to {
    return { rope: self.copy(), start: from, end: from, }
  }
  { rope: self.copy(), start: from, end: to, }
}

///|
/// Inserts text at `offset` in O(log N) via balanced B-tree split and concat.
pub fn Rope::insert(self : Rope, offset : Int32, text : StringView) -> Unit {
  if text.length() == 0 {
    return
  }
  let pos = if offset < 0 {
    0
  } else if offset > self.length() {
    self.length()
  } else {
    offset
  }
  let (left, right) = node_split_utf16(self.root, pos)
  let middle = node_from_view(text)
  self.root = node_concat(node_concat(left, middle), right)
}

///|
/// Adds `text` at the end; the same as inserting at `length`.
pub fn Rope::append(self : Rope, text : StringView) -> Unit {
  if text.length() == 0 {
    return
  }
  self.root = node_concat(self.root, node_from_view(text))
}

///|
/// Returns a new rope formed by concatenating `self` and `other` in O(log N)
/// with structural sharing.
pub fn Rope::concat(self : Rope, other : Rope) -> Rope {
  Rope::from_node(node_concat(self.root, other.root))
}

///|
/// Removes `[start, end)` in O(log N).
pub fn Rope::remove(self : Rope, start~ : Int32, end~ : Int32) -> Unit {
  let len = self.length()
  let from = if start < 0 { 0 } else { start }
  let to = if end > len { len } else { end }
  if from >= to {
    return
  }
  let (left, rest) = node_split_utf16(self.root, from)
  let (_, right) = node_split_utf16(rest, to - from)
  self.root = node_concat(left, right)
}

///|
/// Replaces `[start, end)` with `text`, which is what an editor does on every
/// keystroke and paste.
pub fn Rope::edit(
  self : Rope,
  start~ : Int32,
  end~ : Int32,
  text : StringView,
) -> Unit {
  self.remove(start~, end~)
  self.insert(start, text)
}

///|
/// The offsets at which each line starts, plus one past the end.
pub fn Rope::line_starts(self : Rope) -> Array[Int32] {
  let out : Array[Int32] = [0]
  let leaves : Array[String] = []
  node_collect_leaves(self.root, leaves)
  let mut offset = 0
  for chunk in leaves {
    for i in 0..<chunk.length() {
      if chunk.unsafe_get(i) == 0x000A {
        out.push(offset + i + 1)
      }
    }
    offset = offset + chunk.length()
  }
  out
}

///|
/// The number of lines, which is one more than the number of line breaks, in O(1).
pub fn Rope::line_count(self : Rope) -> Int32 {
  self.root.metrics().lines + 1
}

///|
/// The line a code unit belongs to, in O(log N).
pub fn Rope::line_at(self : Rope, offset : Int32) -> Int32 {
  node_utf16_to_coords(self.root, offset).2
}

///|
/// The UTF-16 offset a line starts at, in O(log N).
pub fn Rope::line_start(self : Rope, line : Int32) -> Int32 {
  node_line_start_utf16(self.root, line)
}

///|
/// Converts a UTF-16 code-unit offset to a Unicode scalar char index in O(log N).
pub fn Rope::utf16_to_char(self : Rope, offset : Int32) -> Int32 {
  node_utf16_to_coords(self.root, offset).0
}

///|
/// Converts a Unicode scalar char index to a UTF-16 code-unit offset in O(log N).
pub fn Rope::char_to_utf16(self : Rope, char_index : Int32) -> Int32 {
  node_char_to_utf16(self.root, char_index)
}

///|
/// Converts a UTF-16 code-unit offset to a UTF-8 byte offset in O(log N).
pub fn Rope::utf16_to_byte(self : Rope, offset : Int32) -> Int32 {
  node_utf16_to_coords(self.root, offset).1
}

///|
/// Converts a UTF-8 byte offset to a UTF-16 code-unit offset in O(log N).
pub fn Rope::byte_to_utf16(self : Rope, byte_offset : Int32) -> Int32 {
  node_byte_to_utf16(self.root, byte_offset)
}

///|
/// Converts a UTF-8 byte offset to a Unicode scalar char index in O(log N).
pub fn Rope::byte_to_char(self : Rope, byte_offset : Int32) -> Int32 {
  let u16 = node_byte_to_utf16(self.root, byte_offset)
  node_utf16_to_coords(self.root, u16).0
}

///|
/// Converts a Unicode scalar char index to a UTF-8 byte offset in O(log N).
pub fn Rope::char_to_byte(self : Rope, char_index : Int32) -> Int32 {
  let u16 = node_char_to_utf16(self.root, char_index)
  node_utf16_to_coords(self.root, u16).1
}

///|
/// Converts a Unicode scalar char index to a 0-based line index in O(log N).
pub fn Rope::char_to_line(self : Rope, char_index : Int32) -> Int32 {
  let u16 = node_char_to_utf16(self.root, char_index)
  node_utf16_to_coords(self.root, u16).2
}

///|
/// Converts a 0-based line index to its starting Unicode char index in O(log N).
pub fn Rope::line_to_char(self : Rope, line : Int32) -> Int32 {
  let u16 = node_line_start_utf16(self.root, line)
  node_utf16_to_coords(self.root, u16).0
}

///|
/// Returns `(line, char_column)` for UTF-16 `offset` in O(log N).
pub fn Rope::line_col_of(self : Rope, offset : Int32) -> (Int32, Int32) {
  let (ch, _, line) = node_utf16_to_coords(self.root, offset)
  let line_ch = self.line_to_char(line)
  (line, ch - line_ch)
}

///|
/// The characters in order, one per code point rather than per code unit.
pub fn Rope::chars(self : Rope) -> Iter[Char] {
  self.to_string().iter()
}

///|
/// The chunks as views, which is what a matcher walks when it does not need the
/// text flattened.
pub fn Rope::chunks(self : Rope) -> Iter[StringView] {
  let leaves : Array[String] = []
  node_collect_leaves(self.root, leaves)
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= leaves.length() {
      None
    } else {
      let chunk = leaves[cursor][:]
      cursor = cursor + 1
      Some(chunk)
    }
  })
}

///|
/// The lines, without their line breaks.
pub fn Rope::lines(self : Rope) -> Iter[StringView] {
  let text = self.to_string()
  let starts = self.line_starts()
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= starts.length() {
      None
    } else {
      let from = starts[cursor]
      let to = if cursor + 1 < starts.length() {
        starts[cursor + 1]
      } else {
        text.length()
      }
      cursor = cursor + 1
      let end = if to > from && text.unsafe_get(to - 1) == 0x000A {
        to - 1
      } else {
        to
      }
      Some(text[:][from:end])
    }
  })
}

///|
/// The whole text, flattened into one string.
pub fn Rope::to_string(self : Rope) -> String {
  let out = StringBuilder()
  node_write_to(self.root, out)
  out.to_string()
}

///|
/// Writes the text into `out` chunk by chunk, without flattening it first.
pub fn Rope::write_to(self : Rope, out : StringBuilder) -> Unit {
  node_write_to(self.root, out)
}

///|
/// Cuts the rope at `offset` in O(log N) and returns the tail.
pub fn Rope::split_off(self : Rope, offset : Int32) -> Rope {
  let (left, right) = node_split_utf16(self.root, offset)
  self.root = left
  Rope::from_node(right)
}

///|
/// A copy that shares immutable B-tree nodes in O(1): an edit to either rope
/// leaves the other alone.
pub fn Rope::copy(self : Rope) -> Rope {
  { chunks: [], starts: [0], root: self.root, }
}

///|
/// Removes all text, leaving an empty rope.
pub fn Rope::clear(self : Rope) -> Unit {
  self.starts = [0]
  self.root = RopeNode::empty()
}
