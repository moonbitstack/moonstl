///| Matching block (`Match`) and diff edit opcode (`Opcode`) types used by
/// [`SequenceMatcher`] and the text diff renderers.

///|
/// One block the two runs share: where it starts in each and how long it is.
#derive(Eq, Debug)
pub(all) struct Match {
  a_start : Int32
  b_start : Int32
  size : Int32
}

///|
pub extend Match with Eq::{equal, not_equal}

///|
pub extend Match with Debug::{to_repr}

///|
/// One step of a diff: what happened to `a[i1..i2]` and `b[j1..j2]`.
#derive(Eq, Debug)
pub(all) enum Opcode {
  Equal(a1~ : Int32, a2~ : Int32, b1~ : Int32, b2~ : Int32)
  Replace(a1~ : Int32, a2~ : Int32, b1~ : Int32, b2~ : Int32)
  Delete(a1~ : Int32, a2~ : Int32, b1~ : Int32, b2~ : Int32)
  Insert(a1~ : Int32, a2~ : Int32, b1~ : Int32, b2~ : Int32)
}

///|
pub extend Opcode with Eq::{equal, not_equal}

///|
pub extend Opcode with Debug::{to_repr}

///|
/// The tag as one word, the way difflib prints it.
pub fn Opcode::tag(self : Opcode) -> String {
  match self {
    Equal(..) => "equal"
    Replace(..) => "replace"
    Delete(..) => "delete"
    Insert(..) => "insert"
  }
}

///|
/// Where the block starts in the first sequence.
pub fn Opcode::a1(self : Opcode) -> Int32 {
  match self {
    Equal(a1~, ..) | Replace(a1~, ..) | Delete(a1~, ..) | Insert(a1~, ..) => a1
  }
}

///|
/// Where the block ends in the first sequence, exclusive.
pub fn Opcode::a2(self : Opcode) -> Int32 {
  match self {
    Equal(a2~, ..) | Replace(a2~, ..) | Delete(a2~, ..) | Insert(a2~, ..) => a2
  }
}

///|
/// Where the block starts in the second sequence.
pub fn Opcode::b1(self : Opcode) -> Int32 {
  match self {
    Equal(b1~, ..) | Replace(b1~, ..) | Delete(b1~, ..) | Insert(b1~, ..) => b1
  }
}

///|
/// Where the block ends in the second sequence, exclusive.
pub fn Opcode::b2(self : Opcode) -> Int32 {
  match self {
    Equal(b2~, ..) | Replace(b2~, ..) | Delete(b2~, ..) | Insert(b2~, ..) => b2
  }
}
