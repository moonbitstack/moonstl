///|
test "RsBitVec rank/select Galois invariants and <3.5% overhead" {
  let n = 8192
  let bits : Array[Bool] = Array(capacity=n)
  let mut state : UInt32 = 42U
  for _ in 0..<n {
    state = state * 1664525U + 1013904223U
    bits.push((state & 3U) == 0U)
  }
  let rs = @succinct.RsBitVec::from_bits(bits[:])
  @test.assert_eq(rs.length(), n)
  @test.assert_eq(rs.overhead_ratio() < 0.035, true)
  let mut ones = 0
  let mut zeros = 0
  for i in 0..<n {
    @test.assert_eq(rs.rank1(i), ones)
    @test.assert_eq(rs.rank0(i), zeros)
    if bits[i] {
      @test.assert_eq(rs.select1(ones), Some(i))
      ones = ones + 1
    } else {
      @test.assert_eq(rs.select0(zeros), Some(i))
      zeros = zeros + 1
    }
  }
  @test.assert_eq(rs.rank1(n), ones)
  @test.assert_eq(rs.rank0(n), zeros)
  @test.assert_eq(rs.select1(ones), None)
  @test.assert_eq(rs.select0(zeros), None)
}

///|
test "EliasFano exact get, next_ge, predecessor on skewed monotone data" {
  let vals : Array[UInt64] = [
    0UL, 3UL, 3UL, 17UL, 100UL, 1024UL, 1025UL, 50000UL, 1000000UL, 1000000UL, 9999999UL,
  ]
  let ef = @succinct.EliasFano::from_sorted(vals[:])
  @test.assert_eq(ef.length(), vals.length())
  for i in 0..<vals.length() {
    @test.assert_eq(ef[i], vals[i])
  }
  @test.assert_eq(ef.next_ge(0UL), Some((0, 0UL)))
  @test.assert_eq(ef.next_ge(4UL), Some((3, 17UL)))
  @test.assert_eq(ef.next_ge(1024UL), Some((5, 1024UL)))
  @test.assert_eq(ef.next_ge(1026UL), Some((7, 50000UL)))
  @test.assert_eq(ef.next_ge(10000000UL), None)
  @test.assert_eq(ef.predecessor(2UL), Some((0, 0UL)))
  @test.assert_eq(ef.predecessor(1024UL), Some((5, 1024UL)))
  @test.assert_eq(
    ef.predecessor(99999999UL),
    Some((vals.length() - 1, 9999999UL)),
  )
}

///|
test "WaveletMatrix differential check against sorted slices" {
  let arr : Array[Int32] = [5, 1, 9, 0, 5, 3, 7, 2, 8, 5, 1, 4, 6, 0, 9, 3]
  let wm = @succinct.WaveletMatrix::from_array(arr[:])
  @test.assert_eq(wm.to_array(), arr)
  for sym in 0..<10 {
    let mut seen = 0
    for pos in 0..<arr.length() {
      @test.assert_eq(wm.rank(sym, pos), seen)
      if arr[pos] == sym {
        @test.assert_eq(wm.select(sym, seen), Some(pos))
        seen = seen + 1
      }
    }
    @test.assert_eq(wm.rank(sym, arr.length()), seen)
    @test.assert_eq(wm.select(sym, seen), None)
  }
  // Exhaustively verify range_kth and 2D range_freq over subranges.
  for l in 0..<arr.length() {
    for r in (l + 1)..<=arr.length() {
      let sub : Array[Int32] = []
      for i in l..<r {
        sub.push(arr[i])
      }
      sub.sort()
      for k in 0..<sub.length() {
        @test.assert_eq(wm.range_kth(l, r, k), Some(sub[k]))
      }
      let mut ref_freq = 0
      for x in sub {
        if x >= 2 && x < 7 {
          ref_freq = ref_freq + 1
        }
      }
      @test.assert_eq(wm.range_freq(l, r, 2, 7), ref_freq)
    }
  }
  @test.assert_eq(wm.prev_value(0, arr.length(), 5), Some(4))
  @test.assert_eq(wm.next_value(0, arr.length(), 5), Some(5))
}
