///|
fn lex_compare_suffix(text : String, a : Int32, b : Int32) -> Int32 {
  let n = text.length()
  let mut i = a
  let mut j = b
  while i < n && j < n {
    let ca = text.unsafe_get(i)
    let cb = text.unsafe_get(j)
    if ca != cb {
      return if ca < cb { -1 } else { 1 }
    }
    i = i + 1
    j = j + 1
  }
  if i == n && j == n {
    0
  } else if i == n {
    -1
  } else {
    1
  }
}

///|
fn naive_suffix_order(text : String) -> Array[Int32] {
  let n = text.length()
  let out : Array[Int32] = []
  for i in 0..<n {
    out.push(i)
  }
  out.sort_by((a, b) => lex_compare_suffix(text, a, b))
  out
}

///|
fn naive_lcp(text : String, i : Int32, j : Int32) -> Int32 {
  let n = text.length()
  let mut k = 0
  while i + k < n &&
        j + k < n &&
        text.unsafe_get(i + k) == text.unsafe_get(j + k) {
    k = k + 1
  }
  k
}

///|
test "sa-is matches naive suffix order and o(1) lcp_query across edge cases" {
  let samples = [
    "", "a", "aaaa", "abababab", "banana", "mississippi", "abracadabra", "mmiissiissiippii",
    "the quick brown fox jumps over the lazy dog",
  ]
  for s in samples {
    let sa = @text.SuffixArray::new(s[:])
    @test.assert_eq(sa.to_array(), naive_suffix_order(s))
    let n = s.length()
    for i in 0..<n {
      for j in 0..<n {
        @test.assert_eq(sa.lcp_query(i, j), naive_lcp(s, i, j))
      }
    }
  }
  // Larger periodic + pseudo-random string (2000 chars) to exercise SA-IS recursion.
  let buf = StringBuilder()
  let mut x = 12345
  for _ in 0..<2000 {
    x = (x * 1103515245 + 12345) & 0x7FFFFFFF
    let ch = (97 + (x >> 16) % 4).unsafe_to_char()
    buf.write_char(ch)
  }
  let big = buf.to_string()
  let sa = @text.SuffixArray::new(big[:])
  let ord = sa.to_array()
  @test.assert_eq(ord.length(), 2000)
  for k in 1..<2000 {
    assert_true(lex_compare_suffix(big, ord[k - 1], ord[k]) < 0)
  }
}

///|
test "aho-corasick dense dfa leftmost-first vs leftmost-longest" {
  let pats : Array[StringView] = ["sam", "samwise", "wise"]
  let ac_first = @text.AhoCorasick::new_with_kind(
    pats,
    kind=@text.MatchKind::LeftmostFirst,
  )
  assert_true(ac_first.is_dfa_built())
  @test.assert_eq(ac_first.find_leftmost("samwise"), Some((0, 0)))
  @test.assert_eq(ac_first.find_non_overlapping("samwise samwise"), [
    (0, 0),
    (2, 3),
    (0, 8),
    (2, 11),
  ])
  let ac_long = @text.AhoCorasick::new_with_kind(
    pats,
    kind=@text.MatchKind::LeftmostLongest,
  )
  assert_true(ac_long.is_dfa_built())
  @test.assert_eq(ac_long.find_leftmost("samwise"), Some((1, 0)))
  @test.assert_eq(ac_long.find_non_overlapping("samwise samwise"), [
    (1, 0),
    (1, 8),
  ])
}

///|
test "b-tree rope random edits match string truth and 4-coordinate round-trips" {
  // Multi-line + BMP + surrogate-pair (emoji) text.
  let sample = "alpha\nbeta café\nrocket 🚀 end\n"
  let rope = @text.Rope::from_string(sample[:])
  @test.assert_eq(rope.to_string(), sample)
  @test.assert_eq(rope.line_count(), 4)
  @test.assert_eq(rope.char_length(), sample.iter().count())
  // Verify UTF-16 <-> char <-> UTF-8 byte round-trips on every char boundary.
  let total_chars = rope.char_length()
  for ci in 0..<=total_chars {
    let u16 = rope.char_to_utf16(ci)
    @test.assert_eq(rope.utf16_to_char(u16), ci)
    let b = rope.char_to_byte(ci)
    @test.assert_eq(rope.byte_to_char(b), ci)
    @test.assert_eq(rope.byte_to_utf16(b), u16)
    @test.assert_eq(rope.utf16_to_byte(u16), b)
  }
  // Line/col lookup
  let l2_start = rope.line_start(2)
  @test.assert_eq(rope.line_col_of(l2_start + 3), (2, 3))
  // 400 random inserts/deletes growing well past leaf size so B-tree branches form.
  let r = @text.Rope::new()
  let mut truth = ""
  let mut state = 42
  for step in 0..<400 {
    state = (state * 1664525 + 1013904223) & 0x7FFFFFFF
    let len = truth.length()
    if step % 3 != 2 || len < 8 {
      let pos = if len == 0 { 0 } else { (state >> 8) % (len + 1) }
      let chunk = if step % 5 == 0 { "line\n" } else { "abcd1234" }
      r.insert(pos, chunk[:])
      truth = truth[:pos].to_owned() + chunk + truth[pos:].to_owned()
    } else {
      let a = (state >> 8) % len
      let rem = len - a
      let span = 1 + (state >> 16) % (if rem < 12 { rem } else { 12 })
      r.remove(start=a, end=a + span)
      truth = truth[:a].to_owned() + truth[a + span:].to_owned()
    }
  }
  @test.assert_eq(r.to_string(), truth)
  @test.assert_eq(r.length(), truth.length())
  assert_true(r.tree_height() >= 1)
}

///|
test "bwt/ibwt round-trip and fmindex matches suffix array" {
  for s in ["", "x", "aaaa", "abab", "banana", "mississippi", "abracadabra"] {
    let (bw, idx) = @text.bwt(s[:])
    @test.assert_eq(@text.ibwt(bw[:], idx), s)
  }
  let text = "banana bandana cabanas banana"
  let sa = @text.SuffixArray::new(text[:])
  let fm = @text.FmIndex::new(text[:], sample_rate=4)
  for pat in ["ana", "ban", "a", "banana", "xyz", " "] {
    let expected = sa.search(pat[:])
    @test.assert_eq(fm.count(pat[:]), expected.length())
    @test.assert_eq(fm.locate(pat[:]), expected)
  }
}

///|
fn dp_distance(a : String, b : String) -> Int32 {
  let m = a.length()
  let n = b.length()
  let prev : Array[Int32] = []
  for j in 0..<=n {
    prev.push(j)
  }
  let cur : Array[Int32] = Array::make(n + 1, 0)
  for i in 1..<=m {
    cur[0] = i
    for j in 1..<=n {
      let cost = if a.unsafe_get(i - 1) == b.unsafe_get(j - 1) { 0 } else { 1 }
      let del = prev[j] + 1
      let ins = cur[j - 1] + 1
      let sub = prev[j - 1] + cost
      let mut best = if del < ins { del } else { ins }
      if sub < best {
        best = sub
      }
      cur[j] = best
    }
    for j in 0..<=n {
      prev[j] = cur[j]
    }
  }
  prev[n]
}

///|
test "myers bit-parallel distance, search, and linear-space diff" {
  let pairs = [
    ("", ""),
    ("abc", ""),
    ("kitten", "sitting"),
    ("saturday", "sunday"),
    ("abcdef", "azced"),
    ("aaaaa", "bbbbb"),
  ]
  for p in pairs {
    @test.assert_eq(@text.myers_distance(p.0[:], p.1[:]), dp_distance(p.0, p.1))
  }
  // Multi-word (> 64 units) bit-parallel verification against 2D DP.
  let long_a = "abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789__tail"
  let long_b = "abcdefg_xyz0123456789ABCDE_GHIJKLMNOPQRSTUVWXYZ0123456789__TAIL!!"
  @test.assert_eq(
    @text.myers_distance(long_a[:], long_b[:]),
    dp_distance(long_a, long_b),
  )
  // Approximate substring search.
  let hits = @text.myers_search("xxxkittenyyy", "sitting"[:], max_dist=3)
  assert_true(hits.length() > 0)
  let exact_hits = @text.myers_search("abracadabra", "cada"[:], max_dist=0)
  @test.assert_eq(exact_hits, [(8, 0)])
  // Linear-space Myers diff reconstructs `b` from `a` with minimal edit count.
  for p in pairs {
    let ops = @text.myers_diff(p.0[:], p.1[:])
    let rebuilt = StringBuilder()
    for op in ops {
      match op {
        Keep(i, j) => {
          @test.assert_eq(p.0.unsafe_get(i), p.1.unsafe_get(j))
          rebuilt.write_char(p.0.unsafe_get(i).to_int().unsafe_to_char())
        }
        Insert(j) =>
          rebuilt.write_char(p.1.unsafe_get(j).to_int().unsafe_to_char())
        Delete(_) => ()
      }
    }
    @test.assert_eq(rebuilt.to_string(), p.1)
  }
}

///|
test "sequence matcher options resolve via moonknob" {
  let cfg : @text.SequenceMatcherOptions[Int32] = {
    autojunk: false,
    junk: x => x == 0,
  }
  let res = @text.SequenceMatcherOptions::resolve(config=cfg, autojunk=true)
  @test.assert_eq(res.autojunk, true)
  assert_true((res.junk)(0))
  assert_false((res.junk)(1))
}
