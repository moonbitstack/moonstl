///| Burrows-Wheeler Transform (`bwt`/`ibwt`) and compressed full-text self-index
/// `FmIndex` built over linear SA-IS + [`@succinct.WaveletMatrix`].

///|
/// Computes the reversible Burrows-Wheeler Transform of `text`, returning
/// `(bwt_text, primary_index)` where `ibwt(bwt_text, primary_index) == text`.
pub fn bwt(text : StringView) -> (String, Int32) {
  let n = text.length()
  if n == 0 {
    return ("", 0)
  }
  let owned = text.to_owned()
  let doubled = owned + owned
  let sa = SuffixArray::new(doubled[:])
  let units : Array[UInt16] = Array(capacity=n)
  let mut primary = 0
  let mut out_idx = 0
  for pos in sa.order {
    if pos < n {
      if pos == 0 {
        primary = out_idx
      }
      let last = if pos == 0 { n - 1 } else { pos - 1 }
      units.push(unit_at(owned[:], last))
      out_idx = out_idx + 1
    }
  }
  let buf = StringBuilder()
  for u in units {
    buf.write_char(u.to_int().unsafe_to_char())
  }
  (buf.to_string(), primary)
}

///|
/// Inverts a Burrows-Wheeler Transform `(transformed, primary_index)` back to
/// the original text in O(n log n) via stable LF-mapping.
pub fn ibwt(transformed : StringView, primary_index : Int32) -> String {
  let n = transformed.length()
  if n == 0 || primary_index < 0 || primary_index >= n {
    return ""
  }
  let pairs : Array[(Int32, Int32)] = Array(capacity=n)
  for i in 0..<n {
    pairs.push((unit_at(transformed, i).to_int(), i))
  }
  pairs.sort_by((a, b) => {
    let c = a.0.compare(b.0)
    if c != 0 {
      c
    } else {
      a.1.compare(b.1)
    }
  })
  let out = StringBuilder()
  let mut row = primary_index
  for _ in 0..<n {
    let (code, next_row) = pairs[row]
    out.write_char(code.unsafe_to_char())
    row = next_row
  }
  out.to_string()
}

///|
/// Compressed full-text FM-Index combining linear SA-IS, a Burrows-Wheeler
/// transform stored in a [`@succinct.WaveletMatrix`], and sampled suffix offsets
/// for O(|P| log sigma) `count` and `locate`.
struct FmIndex {
  text_len : Int32
  wm : @succinct.WaveletMatrix
  c_table : Array[Int32]
  code_to_sym : Map[Int32, Int32]
  sa_samples : Map[Int32, Int32]
  sample_rate : Int32
}

///|
/// Builds an FM-Index over `text` with suffix-array sampling interval
/// `sample_rate` (clamped to `>= 1`; smaller rates speed up `locate`).
pub fn FmIndex::new(text : StringView, sample_rate~ : Int32 = 16) -> FmIndex {
  let n = text.length()
  let sr = if sample_rate < 1 { 1 } else { sample_rate }
  if n == 0 {
    let wm = @succinct.WaveletMatrix::from_array([0][:]) catch {
      _ => abort("moonstl: unreachable empty wavelet matrix")
    }
    return {
      text_len: 0,
      wm,
      c_table: [0],
      code_to_sym: Map([]),
      sa_samples: Map([(0, 0)]),
      sample_rate: sr,
    }
  }
  let owned = text.to_owned()
  let uniq : Array[Int32] = []
  let seen : Map[Int32, Unit] = Map([])
  for i in 0..<n {
    let code = unit_at(owned[:], i).to_int()
    if !seen.contains(code) {
      seen.set(code, ())
      uniq.push(code)
    }
  }
  uniq.sort()
  let code_to_sym : Map[Int32, Int32] = Map([])
  for idx, code in uniq {
    code_to_sym.set(code, idx + 1)
  }
  let sigma = uniq.length() + 1
  let sa = SuffixArray::new(owned[:])
  let bwt_syms : Array[Int32] = Array(capacity=n + 1)
  let counts : Array[Int32] = Array::make(sigma, 0)
  let sa_samples : Map[Int32, Int32] = Map([])
  // Index 0 in the extended SA is the sentinel suffix at text offset `n`.
  let last_sym = code_to_sym.get(unit_at(owned[:], n - 1).to_int()).unwrap()
  bwt_syms.push(last_sym)
  counts[last_sym] = counts[last_sym] + 1
  sa_samples.set(0, n)
  for i in 0..<n {
    let p = sa.order[i]
    let bwt_pos = i + 1
    let sym = if p == 0 {
      0
    } else {
      code_to_sym.get(unit_at(owned[:], p - 1).to_int()).unwrap()
    }
    bwt_syms.push(sym)
    counts[sym] = counts[sym] + 1
    if p % sr == 0 {
      sa_samples.set(bwt_pos, p)
    }
  }
  let c_table : Array[Int32] = Array::make(sigma, 0)
  let mut acc = 0
  for s in 0..<sigma {
    c_table[s] = acc
    acc = acc + counts[s]
  }
  let wm = @succinct.WaveletMatrix::from_array(bwt_syms[:]) catch {
    _ => abort("moonstl: unreachable negative bwt symbol")
  }
  { text_len: n, wm, c_table, code_to_sym, sa_samples, sample_rate: sr, }
}

///|
/// Length of the indexed text in UTF-16 code units.
pub fn FmIndex::length(self : FmIndex) -> Int32 {
  self.text_len
}

///|
/// Configured suffix-array sampling interval.
pub fn FmIndex::sample_rate(self : FmIndex) -> Int32 {
  self.sample_rate
}

///|
fn FmIndex::backward_search(
  self : FmIndex,
  pattern : StringView,
) -> (Int32, Int32) {
  let m = pattern.length()
  if m == 0 || self.text_len == 0 || m > self.text_len {
    return (0, 0)
  }
  let mut lo = 0
  let mut hi = self.text_len + 1
  let mut i = m - 1
  while i >= 0 {
    let sym = match self.code_to_sym.get(unit_at(pattern, i).to_int()) {
      Some(s) => s
      None => return (0, 0)
    }
    let base = self.c_table[sym]
    lo = base + self.wm.rank(sym, lo)
    hi = base + self.wm.rank(sym, hi)
    if lo >= hi {
      return (0, 0)
    }
    i = i - 1
  }
  (lo, hi)
}

///|
/// Counts exact occurrences of `pattern` in O(|pattern| log sigma) time.
pub fn FmIndex::count(self : FmIndex, pattern : StringView) -> Int32 {
  let (lo, hi) = self.backward_search(pattern)
  hi - lo
}

///|
/// Returns all starting offsets of `pattern` in ascending order using sampled
/// LF-steps.
pub fn FmIndex::locate(self : FmIndex, pattern : StringView) -> Array[Int32] {
  let (lo, hi) = self.backward_search(pattern)
  let out : Array[Int32] = []
  let modulus = self.text_len + 1
  for row in lo..<hi {
    let mut cur = row
    let mut steps = 0
    while true {
      match self.sa_samples.get(cur) {
        Some(base) => {
          out.push((base + steps) % modulus)
          break
        }
        None => {
          let sym = self.wm.at(cur)
          cur = self.c_table[sym] + self.wm.rank(sym, cur)
          steps = steps + 1
        }
      }
    }
  }
  out.sort()
  out
}
