///| Linear-time O(n) SA-IS suffix array (Nong, Zhang, Chan 2009), Kasai O(n)
/// LCP construction, and O(1) sparse-table RMQ `lcp_query`.

///|
fn sais_is_lms(is_s : Array[Bool], i : Int32) -> Bool {
  i > 0 && is_s[i] && !is_s[i - 1]
}

///|
fn sais_lms_equal(
  s : Array[Int32],
  is_s : Array[Bool],
  a : Int32,
  b : Int32,
) -> Bool {
  let m = s.length()
  if s[a] != s[b] {
    return false
  }
  let mut d = 1
  while true {
    if a + d >= m || b + d >= m {
      return false
    }
    if s[a + d] != s[b + d] || is_s[a + d] != is_s[b + d] {
      return false
    }
    let la = sais_is_lms(is_s, a + d)
    let lb = sais_is_lms(is_s, b + d)
    if la && lb {
      return true
    }
    if la || lb {
      return false
    }
    d = d + 1
  }
  false
}

///|
fn sais_induce(
  s : Array[Int32],
  sa : Array[Int32],
  is_s : Array[Bool],
  bsize : Array[Int32],
  alpha : Int32,
) -> Unit {
  let m = s.length()
  let ptr : Array[Int32] = Array::make(alpha, 0)
  // Pass 1: induce L-type suffixes from left to right.
  let mut acc = 0
  for c in 0..<alpha {
    ptr[c] = acc
    acc = acc + bsize[c]
  }
  for i in 0..<m {
    let j = sa[i] - 1
    if j >= 0 && !is_s[j] {
      let c = s[j]
      sa[ptr[c]] = j
      ptr[c] = ptr[c] + 1
    }
  }
  // Pass 2: induce S-type suffixes from right to left.
  acc = 0
  for c in 0..<alpha {
    acc = acc + bsize[c]
    ptr[c] = acc - 1
  }
  let mut i = m - 1
  while i >= 0 {
    let j = sa[i] - 1
    if j >= 0 && is_s[j] {
      let c = s[j]
      sa[ptr[c]] = j
      ptr[c] = ptr[c] - 1
    }
    i = i - 1
  }
}

///|
fn sais_core(s : Array[Int32], alpha : Int32) -> Array[Int32] {
  let m = s.length()
  if m == 1 {
    return [0]
  }
  if m == 2 {
    return [1, 0]
  }
  let is_s : Array[Bool] = Array::make(m, false)
  is_s[m - 1] = true
  let mut i = m - 2
  while i >= 0 {
    is_s[i] = s[i] < s[i + 1] || (s[i] == s[i + 1] && is_s[i + 1])
    i = i - 1
  }
  let bsize : Array[Int32] = Array::make(alpha, 0)
  for c in s {
    bsize[c] = bsize[c] + 1
  }
  let sa : Array[Int32] = Array::make(m, -1)
  let tail : Array[Int32] = Array::make(alpha, 0)
  let mut acc = 0
  for c in 0..<alpha {
    acc = acc + bsize[c]
    tail[c] = acc - 1
  }
  let lms_pos : Array[Int32] = []
  for pos in 1..<m {
    if sais_is_lms(is_s, pos) {
      lms_pos.push(pos)
      let c = s[pos]
      sa[tail[c]] = pos
      tail[c] = tail[c] - 1
    }
  }
  sais_induce(s, sa, is_s, bsize, alpha)
  let names : Array[Int32] = Array::make(m, -1)
  let mut prev = -1
  let mut name = -1
  for k in 0..<m {
    let pos = sa[k]
    if sais_is_lms(is_s, pos) {
      if prev < 0 || !sais_lms_equal(s, is_s, prev, pos) {
        name = name + 1
      }
      names[pos] = name
      prev = pos
    }
  }
  let lms_count = lms_pos.length()
  let s1 : Array[Int32] = Array::make(lms_count, 0)
  for k in 0..<lms_count {
    s1[k] = names[lms_pos[k]]
  }
  let sa1 : Array[Int32] = if name + 1 < lms_count {
    sais_core(s1, name + 1)
  } else {
    let inv : Array[Int32] = Array::make(lms_count, 0)
    for k in 0..<lms_count {
      inv[s1[k]] = k
    }
    inv
  }
  for k in 0..<m {
    sa[k] = -1
  }
  acc = 0
  for c in 0..<alpha {
    acc = acc + bsize[c]
    tail[c] = acc - 1
  }
  let mut k = lms_count - 1
  while k >= 0 {
    let pos = lms_pos[sa1[k]]
    let c = s[pos]
    sa[tail[c]] = pos
    tail[c] = tail[c] - 1
    k = k - 1
  }
  sais_induce(s, sa, is_s, bsize, alpha)
  sa
}

///|
fn sais_encode(text : StringView) -> (Array[Int32], Int32) {
  let n = text.length()
  let mut max_u = 0
  for i in 0..<n {
    let u = unit_at(text, i).to_int()
    if u > max_u {
      max_u = u
    }
  }
  let s : Array[Int32] = Array(capacity=n + 1)
  if max_u <= 4096 || max_u <= n * 2 {
    for i in 0..<n {
      s.push(unit_at(text, i).to_int() + 1)
    }
    s.push(0)
    return (s, max_u + 2)
  }
  let uniq : Array[Int32] = []
  let seen : Map[Int32, Unit] = Map([])
  for i in 0..<n {
    let u = unit_at(text, i).to_int()
    if !seen.contains(u) {
      seen.set(u, ())
      uniq.push(u)
    }
  }
  uniq.sort()
  let rank_map : Map[Int32, Int32] = Map([])
  for idx, u in uniq {
    rank_map.set(u, idx + 1)
  }
  for i in 0..<n {
    s.push(rank_map.get(unit_at(text, i).to_int()).unwrap())
  }
  s.push(0)
  (s, uniq.length() + 1)
}

///|
/// The suffixes of a text in sorted order, built in linear O(n) time via SA-IS
/// (induced sorting) with Kasai O(n) LCP and O(1) sparse-table RMQ queries.
///
/// ```mbt check
/// test {
///   let array : @text.SuffixArray = @text.SuffixArray::new("banana")
///   @test.assert_eq(array.search("ana"), [1, 3])
///   @test.assert_eq(array.length(), 6)
/// }
/// ```
pub struct SuffixArray {
  text_ : String
  order : Array[Int32]
  ranks : Array[Int32]
  priv lcp_cache : Array[Int32]
  priv rmq : Array[Array[Int32]]
}

///|
/// The suffix array of `text`: the offset of every suffix, sorted by the suffix.
pub fn SuffixArray::new(text : StringView) -> SuffixArray {
  let n = text.length()
  if n == 0 {
    return { text_: "", order: [], ranks: [], lcp_cache: [], rmq: [], }
  }
  let (encoded, alpha) = sais_encode(text)
  let raw_sa = sais_core(encoded, alpha)
  let order : Array[Int32] = Array(capacity=n)
  for i in 1..<=n {
    order.push(raw_sa[i])
  }
  let ranks : Array[Int32] = Array::make(n, 0)
  for i in 0..<n {
    ranks[order[i]] = i
  }
  let text_owned = text.to_owned()
  let lcp_cache : Array[Int32] = Array::make(n, 0)
  let mut common = 0
  for start in 0..<n {
    let at = ranks[start]
    if at == 0 {
      common = 0
      continue
    }
    let other = order[at - 1]
    while start + common < n &&
          other + common < n &&
          unit_at(text_owned[:], start + common) ==
          unit_at(text_owned[:], other + common) {
      common = common + 1
    }
    lcp_cache[at] = common
    if common > 0 {
      common = common - 1
    }
  }
  let rmq = build_rmq(lcp_cache)
  { text_: text_owned, order, ranks, lcp_cache, rmq, }
}

///|
/// The Kasai LCP array: `lcp[i]` is how many units suffix `order[i]` shares with
/// suffix `order[i - 1]`. It costs one pass because a suffix and its neighbour
/// never lose more than one unit of common prefix as the start moves forward.
pub fn SuffixArray::lcp_array(self : SuffixArray) -> Array[Int32] {
  self.lcp_cache.copy()
}

///|
/// Every occurrence of `pattern`, in increasing order. The suffixes that start
/// with the pattern are contiguous in the sorted order, so the search is two
/// binary searches and a scan.
pub fn SuffixArray::search(
  self : SuffixArray,
  pattern : StringView,
) -> Array[Int32] {
  let found : Array[Int32] = []
  let n = self.order.length()
  let m = pattern.length()
  if m == 0 || m > n {
    return found
  }
  let mut low = 0
  let mut high = n
  while low < high {
    let mid = (low + high) / 2
    if self.compare_prefix(self.order[mid], pattern) < 0 {
      low = mid + 1
    } else {
      high = mid
    }
  }
  let mut at = low
  while at < n && self.compare_prefix(self.order[at], pattern) == 0 {
    found.push(self.order[at])
    at = at + 1
  }
  found.sort()
  found
}

///|
/// Compares the prefix of suffix `start` with `pattern`, which is what the
/// binary searches order by.
fn SuffixArray::compare_prefix(
  self : SuffixArray,
  start : Int32,
  pattern : StringView,
) -> Int32 {
  let n = self.text_.length()
  let m = pattern.length()
  let mut i = 0
  while i < m {
    if start + i >= n {
      return -1
    }
    let left = unit_at(self.text_[:], start + i)
    let right = unit_at(pattern, i)
    if left < right {
      return -1
    }
    if left > right {
      return 1
    }
    i = i + 1
  }
  0
}

///|
/// How many suffixes the array holds, which is the length of the text.
pub fn SuffixArray::length(self : SuffixArray) -> Int32 {
  self.order.length()
}

///|
/// The text the array was built from.
pub fn SuffixArray::text(self : SuffixArray) -> String {
  self.text_
}

///|
/// The sorted starting offsets of the suffixes.
pub fn SuffixArray::to_array(self : SuffixArray) -> Array[Int32] {
  self.order.copy()
}
