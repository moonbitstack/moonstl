///| Text diff renderers (`unified_diff`, `context_diff`, `ndiff`, `restore`)
/// and close-match fuzzy ranking built on [`SequenceMatcher`].

///|
/// Whether a line carries nothing a reader would miss: a blank line or a line
/// that is only a comment marker, which is difflib's `IS_LINE_JUNK`.
pub fn is_line_junk(line : StringView) -> Bool {
  let trimmed = line.to_owned().trim()
  trimmed.length() == 0 || trimmed == "#"
}

///|
/// Whether a character is junk in a character diff: whitespace, which difflib
/// treats as noise when it diffs text rather than lines.
pub fn is_character_junk(ch : Char) -> Bool {
  // Space, tab, carriage return, vertical tab, form feed and newline, by code
  // point so the source holds no control characters.
  let code = ch.to_int()
  code == 32 ||
  code == 9 ||
  code == 10 ||
  code == 11 ||
  code == 12 ||
  code == 13
}

///|
/// The lines of a text, without their breaks, which is what the diff formats
/// take.
pub fn lines_of(text : StringView) -> Array[StringView] {
  let out : Array[StringView] = []
  let mut start = 0
  for i in 0..<text.length() {
    if text.unsafe_get(i) == 0x000A {
      out.push(text[start:i])
      start = i + 1
    }
  }
  if start < text.length() {
    out.push(text[start:])
  }
  out
}

///|
/// A unified diff: the two file headers, then each hunk with `n` lines of
/// context, the way `diff -u` and difflib's `unified_diff` write it.
pub fn unified_diff(
  a : StringView,
  b : StringView,
  fromfile~ : StringView = "",
  tofile~ : StringView = "",
  n~ : Int32 = 3,
) -> String {
  let left = lines_of(a)
  let right = lines_of(b)
  let matcher : SequenceMatcher[StringView] = SequenceMatcher::new(
    left[:],
    right[:],
  )
  let opcodes = matcher.get_opcodes()
  let out = StringBuilder()
  out.write_string("--- \{fromfile}\n")
  out.write_string("+++ \{tofile}\n")
  let mut group : Array[Opcode] = []
  let groups : Array[Array[Opcode]] = []
  for opcode in opcodes {
    if opcode.tag() == "equal" && opcode.a2() - opcode.a1() > 2 * n {
      group.push(
        Equal(
          a1=opcode.a1(),
          a2=opcode.a1() + n,
          b1=opcode.b1(),
          b2=opcode.b1() + n,
        ),
      )
      groups.push(group)
      group = []
      group.push(
        Equal(
          a1=opcode.a2() - n,
          a2=opcode.a2(),
          b1=opcode.b2() - n,
          b2=opcode.b2(),
        ),
      )
    } else {
      group.push(opcode)
    }
  }
  if group.length() > 0 && !(group.length() == 1 && group[0].tag() == "equal") {
    groups.push(group)
  }
  let mut first = true
  for items in groups {
    if items.length() == 0 {
      continue
    }
    let head = items[0]
    let tail = items[items.length() - 1]
    if first && head.tag() == "equal" {
      first = false
    }
    out.write_string(
      "@@ -\{head.a1() + 1},\{tail.a2() - head.a1()} +\{head.b1() + 1},\{tail.b2() - head.b1()} @@\n",
    )
    for opcode in items {
      match opcode.tag() {
        "equal" =>
          for i in opcode.a1()..<opcode.a2() {
            out.write_string(" ")
            out.write_string(left[i].to_owned())
            out.write_string("\n")
          }
        "delete" =>
          for i in opcode.a1()..<opcode.a2() {
            out.write_string("-")
            out.write_string(left[i].to_owned())
            out.write_string("\n")
          }
        "insert" =>
          for j in opcode.b1()..<opcode.b2() {
            out.write_string("+")
            out.write_string(right[j].to_owned())
            out.write_string("\n")
          }
        _ => {
          for i in opcode.a1()..<opcode.a2() {
            out.write_string("-")
            out.write_string(left[i].to_owned())
            out.write_string("\n")
          }
          for j in opcode.b1()..<opcode.b2() {
            out.write_string("+")
            out.write_string(right[j].to_owned())
            out.write_string("\n")
          }
        }
      }
    }
  }
  out.to_string()
}

///|
/// A context diff: the same idea as the unified one, with the older `***` and
/// `---` hunk headers and the `!` marker for a replaced line.
pub fn context_diff(
  a : StringView,
  b : StringView,
  fromfile~ : StringView = "",
  tofile~ : StringView = "",
  n~ : Int32 = 3,
) -> String {
  let left = lines_of(a)
  let right = lines_of(b)
  let matcher : SequenceMatcher[StringView] = SequenceMatcher::new(
    left[:],
    right[:],
  )
  let opcodes = matcher.get_opcodes()
  let out = StringBuilder()
  out.write_string("*** \{fromfile}\n")
  out.write_string("--- \{tofile}\n")
  let mut prefix : Array[Opcode] = []
  let mut changed : Array[Opcode] = []
  let mut first = true
  for opcode in opcodes {
    if opcode.tag() == "equal" && opcode.a2() - opcode.a1() > 2 * n {
      let head = Equal(
        a1=opcode.a1(),
        a2=opcode.a1() + n,
        b1=opcode.b1(),
        b2=opcode.b1() + n,
      )
      let tail = Equal(
        a1=opcode.a2() - n,
        a2=opcode.a2(),
        b1=opcode.b2() - n,
        b2=opcode.b2(),
      )
      if changed.length() > 0 || prefix.length() > 0 {
        emit_context_hunk(out, prefix, changed, head, left, right, first)
        first = false
      }
      prefix = [tail]
      changed = []
    } else if opcode.tag() == "equal" {
      prefix.push(opcode)
    } else {
      changed.push(opcode)
    }
  }
  if changed.length() > 0 {
    emit_context_hunk(
      out,
      prefix,
      changed,
      Equal(a1=0, a2=0, b1=0, b2=0),
      left,
      right,
      first,
    )
  }
  out.to_string()
}

///|
/// Writes one context hunk: the `***` range with the old lines, then the `---`
/// range with the new ones.
fn emit_context_hunk(
  out : StringBuilder,
  prefix : Array[Opcode],
  changed : Array[Opcode],
  suffix : Opcode,
  left : Array[StringView],
  right : Array[StringView],
  first : Bool,
) -> Unit {
  let mut a_start = -1
  let mut a_end = -1
  let mut b_start = -1
  let mut b_end = -1
  for opcode in prefix {
    if a_start < 0 {
      a_start = opcode.a1()
      b_start = opcode.b1()
    }
    a_end = opcode.a2()
    b_end = opcode.b2()
  }
  for opcode in changed {
    if a_start < 0 {
      a_start = opcode.a1()
      b_start = opcode.b1()
    }
    a_end = opcode.a2()
    b_end = opcode.b2()
  }
  if suffix.a2() > 0 {
    if a_start < 0 {
      a_start = suffix.a1()
      b_start = suffix.b1()
    }
    a_end = suffix.a2()
    b_end = suffix.b2()
  }
  if a_start < 0 {
    return
  }
  let _ = first
  out.write_string("*** \{a_start + 1},\{a_end} ****\n")
  for opcode in prefix {
    for i in opcode.a1()..<opcode.a2() {
      out.write_string("  \{left[i].to_owned()}\n")
    }
  }
  for opcode in changed {
    let marker = if opcode.tag() == "delete" { "- " } else { "! " }
    for i in opcode.a1()..<opcode.a2() {
      out.write_string("\{marker}\{left[i].to_owned()}\n")
    }
  }
  if suffix.a2() > 0 {
    for i in suffix.a1()..<suffix.a2() {
      out.write_string("  \{left[i].to_owned()}\n")
    }
  }
  out.write_string("--- \{b_start + 1},\{b_end} ----\n")
  for opcode in prefix {
    for j in opcode.b1()..<opcode.b2() {
      out.write_string("  \{right[j].to_owned()}\n")
    }
  }
  for opcode in changed {
    let marker = if opcode.tag() == "insert" { "+ " } else { "! " }
    for j in opcode.b1()..<opcode.b2() {
      out.write_string("\{marker}\{right[j].to_owned()}\n")
    }
  }
  if suffix.b2() > 0 {
    for j in suffix.b1()..<suffix.b2() {
      out.write_string("  \{right[j].to_owned()}\n")
    }
  }
}

///|
/// The `ndiff` form: every line of either file, marked with `- `, `+ ` or `  `.
pub fn ndiff(a : StringView, b : StringView) -> String {
  let left = lines_of(a)
  let right = lines_of(b)
  let matcher : SequenceMatcher[StringView] = SequenceMatcher::new(
    left[:],
    right[:],
  )
  let out = StringBuilder()
  for opcode in matcher.get_opcodes() {
    match opcode.tag() {
      "equal" =>
        for i in opcode.a1()..<opcode.a2() {
          out.write_string("  \{left[i].to_owned()}\n")
        }
      "delete" =>
        for i in opcode.a1()..<opcode.a2() {
          out.write_string("- \{left[i].to_owned()}\n")
        }
      "insert" =>
        for j in opcode.b1()..<opcode.b2() {
          out.write_string("+ \{right[j].to_owned()}\n")
        }
      _ => {
        for i in opcode.a1()..<opcode.a2() {
          out.write_string("- \{left[i].to_owned()}\n")
        }
        for j in opcode.b1()..<opcode.b2() {
          out.write_string("+ \{right[j].to_owned()}\n")
        }
      }
    }
  }
  out.to_string()
}

///|
/// The lines of a diff with their markers removed, which is how a diff is turned
/// back into the text it describes.
pub fn restore(diff : StringView) -> String {
  let out = StringBuilder()
  for line in lines_of(diff) {
    if line.length() >= 2 {
      let first = line.unsafe_get(0)
      if first == 0x0020 || first == 0x002D || first == 0x002B {
        out.write_string(line[2:].to_owned())
        out.write_string("\n")
      }
    }
  }
  out.to_string()
}

///|
/// The `n` strings of `possibilities` closest to `word`, each scoring at least
/// `cutoff` with the two runs read as character sequences.
pub fn get_close_matches(
  word : StringView,
  possibilities : ArrayView[StringView],
  n~ : Int32 = 3,
  cutoff~ : Double = 0.6,
) -> Array[StringView] {
  let target : Array[Char] = word.to_owned().iter().to_array()
  let scored : Array[(Double, Int32, StringView)] = []
  for i, candidate in possibilities {
    let chars : Array[Char] = candidate.to_owned().iter().to_array()
    let matcher : SequenceMatcher[Char] = SequenceMatcher::new(
      target[:],
      chars[:],
    )
    let score = matcher.ratio()
    if score >= cutoff {
      scored.push((score, i, candidate))
    }
  }
  scored.sort_by((a, b) => {
    let order = b.0.compare(a.0)
    if order != 0 {
      order
    } else {
      a.1.compare(b.1)
    }
  })
  let out : Array[StringView] = []
  let limit = if n < 0 {
    0
  } else if n > scored.length() {
    scored.length()
  } else {
    n
  }
  for i in 0..<limit {
    out.push(scored[i].2)
  }
  out
}
