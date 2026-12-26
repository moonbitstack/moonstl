// The sequence matcher and the diff formats built on it, following the
// algorithm Python's difflib uses: an index of the elements of the second run, a
// longest-match search that extends around its seed, and the junk heuristics
// that keep a diff readable.

///|
/// What counts as junk, and whether the popular-element heuristic runs.
///
/// `autojunk` is difflib's defence against a diff of a run with hundreds of
/// identical lines: an element of a run of two hundred or more that appears in
/// more than one percent of it is treated as junk, because matching on it would
/// produce a diff no reader can use.
pub(all) struct SequenceMatcherOptions[T] {
  autojunk : Bool
  junk : (T) -> Bool
}

///|
/// The preset: the popular-element heuristic on, and nothing treated as junk.
pub fn[T] sequence_matcher_options() -> SequenceMatcherOptions[T] {
  { autojunk: true, junk: _ => false, }
}

///|
pub impl[T] @moonknob.Mergeable for SequenceMatcherOptions[T] with fn merge_into(
  self,
  extra,
  merge,
  prefix,
) {
  let k_auto = @moonknob.Merge::scoped_name(prefix, "autojunk")
  let k_junk = @moonknob.Merge::scoped_name(prefix, "junk")
  let use_extra_junk = merge.pick(k_junk, 0, Some(1)) == 1
  {
    autojunk: merge.pick(k_auto, self.autojunk, Some(extra.autojunk)),
    junk: if use_extra_junk {
      extra.junk
    } else {
      self.junk
    },
  }
}

///|
/// Resolves `SequenceMatcherOptions` through `@moonknob.Merge` across
/// `Preset < Config < Flat`.
pub fn[T] SequenceMatcherOptions::resolve(
  config? : SequenceMatcherOptions[T],
  autojunk? : Bool,
  junk? : (T) -> Bool,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
) -> SequenceMatcherOptions[T] {
  let preset : SequenceMatcherOptions[T] = sequence_matcher_options()
  let base = match config {
    Some(cfg) => @spec.merge_options(preset, cfg, wins~)
    None => preset
  }
  let m = @moonknob.Merge::new(wins)
  let resolved_junk = match junk {
    Some(f) => if m.pick("junk", 0, Some(1)) == 1 { f } else { base.junk }
    None => base.junk
  }
  {
    autojunk: m.pick("autojunk", base.autojunk, autojunk),
    junk: resolved_junk,
  }
}

///|
/// A matcher over two runs: it indexes the second one, finds the longest block
/// the two share, and reports the matching blocks and the steps between them.
///
/// ```mbt check
/// test {
///   let left : Array[Char] = "abcd".iter().to_array()
///   let right : Array[Char] = "bcde".iter().to_array()
///   let matcher : @text.SequenceMatcher[Char] = @text.SequenceMatcher::new(
///     left[:],
///     right[:],
///   )
///   @test.assert_eq(matcher.ratio() > 0.7, true)
///   let blocks = matcher.get_matching_blocks()
///   @test.assert_eq(blocks.length(), 2)
/// }
/// ```
pub struct SequenceMatcher[T] {
  a : Array[T]
  b : Array[T]
  options : SequenceMatcherOptions[T]
  mut b2j : Map[T, Array[Int32]]
  mut bjunk : Array[Bool]
  mut bpopular : Map[T, Unit]
}

///|
/// A matcher over the two sequences; `options` decides what is junk and, for text, which lines or characters count as such.
pub fn[T : Hash + Eq] SequenceMatcher::new(
  a : ArrayView[T],
  b : ArrayView[T],
  options~ : SequenceMatcherOptions[T] = sequence_matcher_options(),
) -> SequenceMatcher[T] {
  let first : Array[T] = a.to_owned()
  let second : Array[T] = b.to_owned()
  let matcher : SequenceMatcher[T] = {
    a: first,
    b: second,
    options,
    b2j: Map([]),
    bjunk: [],
    bpopular: Map([]),
  }
  matcher.index_b()
  matcher
}

///|
/// Builds the element index and applies the junk heuristics: an element the
/// caller calls junk, and, when `autojunk` is on, one that appears in more than
/// one percent of a run of two hundred or more.
fn[T : Hash + Eq] SequenceMatcher::index_b(self : SequenceMatcher[T]) -> Unit {
  let junk : Array[Bool] = []
  for _ in 0..<self.b.length() {
    junk.push(false)
  }
  let positions : Map[T, Array[Int32]] = Map([])
  for i in 0..<self.b.length() {
    let element = self.b[i]
    if (self.options.junk)(element) {
      junk[i] = true
    } else {
      match positions.get(element) {
        Some(list) => list.push(i)
        None => positions.set(element, [i])
      }
    }
  }
  if self.options.autojunk && self.b.length() >= 200 {
    let threshold = self.b.length() / 100 + 1
    let popular : Map[T, Unit] = Map([])
    for (element, list) in positions.iter() {
      if list.length() > threshold {
        popular.set(element, ())
      }
    }
    for i in 0..<self.b.length() {
      if popular.contains(self.b[i]) {
        junk[i] = true
      }
    }
    for element in popular.keys() {
      positions.remove(element)
    }
  }
  self.b2j = positions
  self.bjunk = junk
  self.bpopular = Map([])
}

///|
/// The longest block shared by `a[alo..ahi]` and `b[blo..bhi]`, as
/// `(a_start, b_start, size)`. The search takes each element of the first run
/// that occurs in the second, walks the positions it holds, and extends the
/// match in both directions, so the result is the same block difflib reports.
pub fn[T : Hash + Eq] SequenceMatcher::find_longest_match(
  self : SequenceMatcher[T],
  alo : Int32,
  ahi : Int32,
  blo : Int32,
  bhi : Int32,
) -> Match {
  let mut best_i = alo
  let mut best_j = blo
  let mut best_size = 0
  let mut j2len : Map[Int32, Int32] = Map([])
  for i in alo..<ahi {
    let element = self.a[i]
    let next : Map[Int32, Int32] = Map([])
    match self.b2j.get(element) {
      Some(positions) =>
        for j in positions {
          if j < blo {
            continue
          }
          if j >= bhi {
            break
          }
          let length = match j2len.get(j - 1) {
            Some(previous) => previous + 1
            None => 1
          }
          next.set(j, length)
          if length > best_size {
            best_i = i + 1 - length
            best_j = j + 1 - length
            best_size = length
          }
        }
      None => ()
    }
    j2len = next
  }
  while best_i > alo && best_j > blo && self.bjunk[best_j - 1] {
    best_i = best_i - 1
    best_j = best_j - 1
    best_size = best_size + 1
  }
  while best_i + best_size < ahi &&
        best_j + best_size < bhi &&
        self.bjunk[best_j + best_size] {
    best_size = best_size + 1
  }
  { a_start: best_i, b_start: best_j, size: best_size, }
}

///|
/// The matching blocks, in order, ending with the empty block at the end of
/// both runs that difflib appends.
pub fn[T : Hash + Eq] SequenceMatcher::get_matching_blocks(
  self : SequenceMatcher[T],
) -> Array[Match] {
  let blocks : Array[Match] = []
  let queue : Array[(Int32, Int32, Int32, Int32)] = [
    (0, self.a.length(), 0, self.b.length()),
  ]
  while queue.length() > 0 {
    let (alo, ahi, blo, bhi) = queue.pop().unwrap()
    let found = self.find_longest_match(alo, ahi, blo, bhi)
    let (i, j, size) = (found.a_start, found.b_start, found.size)
    if size > 0 {
      blocks.push(found)
      if alo < i && blo < j {
        queue.push((alo, i, blo, j))
      }
      if i + size < ahi && j + size < bhi {
        queue.push((i + size, ahi, j + size, bhi))
      }
    }
  }
  blocks.sort_by((left, right) => {
    let order = left.a_start.compare(right.a_start)
    if order != 0 {
      order
    } else {
      left.b_start.compare(right.b_start)
    }
  })
  let merged : Array[Match] = []
  for block in blocks {
    if merged.length() > 0 {
      let last = merged[merged.length() - 1]
      if last.a_start + last.size == block.a_start &&
        last.b_start + last.size == block.b_start {
        merged[merged.length() - 1] = {
          a_start: last.a_start,
          b_start: last.b_start,
          size: last.size + block.size,
        }
        continue
      }
    }
    merged.push(block)
  }
  merged.push({ a_start: self.a.length(), b_start: self.b.length(), size: 0, })
  merged
}

///|
/// The steps a diff is made of: one per gap between the matching blocks.
pub fn[T : Hash + Eq] SequenceMatcher::get_opcodes(
  self : SequenceMatcher[T],
) -> Array[Opcode] {
  let opcodes : Array[Opcode] = []
  let mut i = 0
  let mut j = 0
  for block in self.get_matching_blocks() {
    let (ai, bj, size) = (block.a_start, block.b_start, block.size)
    let tag = if i < ai && j < bj {
      Some(Replace(a1=i, a2=ai, b1=j, b2=bj))
    } else if i < ai {
      Some(Delete(a1=i, a2=ai, b1=j, b2=bj))
    } else if j < bj {
      Some(Insert(a1=i, a2=ai, b1=j, b2=bj))
    } else {
      None
    }
    match tag {
      Some(opcode) => opcodes.push(opcode)
      None => ()
    }
    if size > 0 {
      opcodes.push(Equal(a1=ai, a2=ai + size, b1=bj, b2=bj + size))
    }
    i = ai + size
    j = bj + size
  }
  opcodes
}

///|
/// Twice the number of matched elements over the total, which is one when the
/// runs are equal and zero when they share nothing.
pub fn[T : Hash + Eq] SequenceMatcher::ratio(
  self : SequenceMatcher[T],
) -> Double {
  let mut matches = 0
  for block in self.get_matching_blocks() {
    matches = matches + block.size
  }
  let total = self.a.length() + self.b.length()
  if total == 0 {
    1.0
  } else {
    2.0 * matches.to_double() / total.to_double()
  }
}

///|
/// An upper bound on the ratio that costs one pass: the elements of the first
/// run that the second one holds at all.
pub fn[T : Hash + Eq] SequenceMatcher::quick_ratio(
  self : SequenceMatcher[T],
) -> Double {
  let available : Map[T, Int32] = Map([])
  for element in self.b {
    match available.get(element) {
      Some(count) => available.set(element, count + 1)
      None => available.set(element, 1)
    }
  }
  let mut matches = 0
  for element in self.a {
    match available.get(element) {
      Some(count) =>
        if count > 0 {
          matches = matches + 1
          available.set(element, count - 1)
        }
      None => ()
    }
  }
  let total = self.a.length() + self.b.length()
  if total == 0 {
    1.0
  } else {
    2.0 * matches.to_double() / total.to_double()
  }
}

///|
/// The cheapest of the three ratios, which only looks at the two lengths.
pub fn[T] SequenceMatcher::real_quick_ratio(
  self : SequenceMatcher[T],
) -> Double {
  let total = self.a.length() + self.b.length()
  if total == 0 {
    1.0
  } else {
    2.0 *
    (if self.a.length() < self.b.length() {
      self.a.length()
    } else {
      self.b.length()
    }).to_double() /
    total.to_double()
  }
}
