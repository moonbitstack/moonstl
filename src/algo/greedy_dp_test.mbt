///|
test "greedy algorithms: interval_schedule, fractional_knapsack, huffman_codes" {
  let ivs = [(1, 4), (3, 5), (0, 6), (5, 7), (3, 9), (5, 9), (6, 10), (8, 11)]
  let chosen = @algo.interval_schedule(ivs)
  assert_eq(chosen.length(), 3)
  for i in 1..<chosen.length() {
    assert_true(ivs[chosen[i]].0 >= ivs[chosen[i - 1]].1)
  }

  let (val, parts) = @algo.fractional_knapsack(
    [(10.0, 60.0), (20.0, 100.0), (30.0, 120.0)],
    50.0,
  )
  assert_true((val - 240.0).abs() < 1.0e-9)
  assert_eq(parts.length(), 3)

  let codes = @algo.huffman_codes([5.0, 9.0, 12.0, 13.0, 16.0, 45.0])
  assert_eq(codes.length(), 6)
  // Prefix-free check
  for i in 0..<codes.length() {
    for j in 0..<codes.length() {
      if i != j {
        assert_false(codes[j].has_prefix(codes[i]))
      }
    }
  }
  assert_eq(codes[5].length(), 1)
}

///|
test "dp algorithms: max_subarray, lis, lcs, knapsack, coin_change, mo_solve" {
  let (sum, l, r) = @algo.max_subarray([
    -2.0, 1.0, -3.0, 4.0, -1.0, 2.0, 1.0, -5.0, 4.0,
  ]).unwrap()
  assert_true((sum - 6.0).abs() < 1.0e-9)
  assert_eq((l, r), (3, 7))

  let seq = [10, 9, 2, 5, 3, 7, 101, 18]
  let idx = @algo.lis(seq)
  assert_eq(idx.length(), 4)
  for i in 1..<idx.length() {
    assert_true(seq[idx[i]] > seq[idx[i - 1]])
  }

  let common = @algo.lcs([1, 2, 3, 4, 1], [3, 4, 1, 2, 1, 3])
  assert_eq(common.length(), 3)

  let (k01, chosen) = @algo.knapsack_01(
    [(2, 3.0), (3, 4.0), (4, 5.0), (5, 6.0)],
    5,
  )
  assert_true((k01 - 7.0).abs() < 1.0e-9)
  assert_eq(chosen, [0, 1])

  assert_true(
    (@algo.knapsack_unbounded([(2, 3.0), (3, 5.0)], 7) - 11.0).abs() < 1.0e-9,
  )
  assert_eq(@algo.coin_change([1, 3, 4], 6), Some(2))
  assert_eq(@algo.coin_change([2], 3), None)

  // Mo's algorithm: range sum verification against brute force
  let a = [1, 2, 3, 4, 5, 6]
  let qs = [(0, 6), (1, 4), (2, 5), (0, 2), (4, 6)]
  let mut cur = 0
  let ans = @algo.mo_solve(
    a.length(),
    qs,
    fn(i) { cur += a[i] },
    fn(i) { cur -= a[i] },
    fn() { cur },
  )
  for i in 0..<qs.length() {
    let mut expected = 0
    for k in qs[i].0..<qs[i].1 {
      expected += a[k]
    }
    assert_eq(ans[i], Some(expected))
  }
}
