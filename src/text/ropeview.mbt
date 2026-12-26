///| Window view (`RopeView`) and streaming builder (`RopeBuilder`) for [`Rope`].

///|
/// A window into a rope. It holds its own copy of the rope's chunk list, so an
/// edit to the rope does not move the text under the window.
///
/// ```mbt check
/// test {
///   let rope : @text.Rope = @text.Rope::from_string("abcdef")
///   let window = rope.slice(start=2, end=4)
///   assert_true(window.to_string() == "cd")
///   assert_true(window.length() == 2)
/// }
/// ```
pub struct RopeView {
  rope : Rope
  start : Int32
  end : Int32
}

///|
/// How many UTF-16 code units the view covers.
pub fn RopeView::length(self : RopeView) -> Int32 {
  self.end - self.start
}

///|
/// How many characters the view covers, which is fewer than the code units when the text carries surrogate pairs.
pub fn RopeView::char_length(self : RopeView) -> Int32 {
  self.to_string().iter().count()
}

///|
/// A view of the part from `start` up to `end`, clamped to what this view already covers.
pub fn RopeView::slice(
  self : RopeView,
  start~ : Int32,
  end~ : Int32,
) -> RopeView {
  let from = self.start + (if start < 0 { 0 } else { start })
  let to = self.start + (if end > self.length() { self.length() } else { end })
  { rope: self.rope, start: from, end: to, }
}

///|
/// The part of the text the view covers, as a new string.
pub fn RopeView::to_string(self : RopeView) -> String {
  let out = StringBuilder()
  node_write_slice(self.rope.root, 0, self.start, self.end, out)
  out.to_string()
}

///|
/// The characters the view covers, in order.
pub fn RopeView::chars(self : RopeView) -> Iter[Char] {
  self.to_string().iter()
}

///|
/// The lines the view covers, without their line breaks.
pub fn RopeView::lines(self : RopeView) -> Iter[StringView] {
  self.to_rope().lines()
}

///|
/// The window as a rope of its own.
pub fn RopeView::to_rope(self : RopeView) -> Rope {
  Rope::from_string(self.to_string()[:])
}

///|
/// Builds a rope by appending, which is what a reader or a parser wants: one
/// chunk per append, and one reindex at the end.
///
/// ```mbt check
/// test {
///   let builder : @text.RopeBuilder = @text.RopeBuilder::new()
///   builder.append("one ")
///   builder.append("two")
///   let rope = builder.finish()
///   assert_true(rope.to_string() == "one two")
/// }
/// ```
pub struct RopeBuilder {
  chunks : Array[String]
}

///|
/// An empty builder.
pub fn RopeBuilder::new() -> RopeBuilder {
  { chunks: [], }
}

///|
/// Adds text to the end of what the builder has gathered.
pub fn RopeBuilder::append(self : RopeBuilder, text : StringView) -> Unit {
  if text.length() > 0 {
    self.chunks.push(text.to_owned())
  }
}

///|
/// The rope the builder has gathered.
pub fn RopeBuilder::finish(self : RopeBuilder) -> Rope {
  let mut root = RopeNode::empty()
  for chunk in self.chunks {
    root = node_concat(root, node_from_view(chunk[:]))
  }
  Rope::from_node(root)
}
