///|
test "differential: generators match itertools" {
  let perm_pool : Array[Int32] = [1, 2, 3]
  let combo_pool : Array[Int32] = [1, 2, 3, 4]
  let cart_pools : Array[ArrayView[Int32]] = [[1, 2][:], [3, 4][:], [5][:]]
  @test.assert_eq(@iter.Permutations::new(perm_pool[:]).iter().to_array(), [
    [1, 2, 3],
    [1, 3, 2],
    [2, 1, 3],
    [2, 3, 1],
    [3, 1, 2],
    [3, 2, 1],
  ])
  @test.assert_eq(
    @iter.Permutations::new(perm_pool[:], length=2).iter().to_array(),
    [[1, 2], [1, 3], [2, 1], [2, 3], [3, 1], [3, 2]],
  )
  @test.assert_eq(
    @iter.Combinations::new(combo_pool[:], k=3).iter().to_array(),
    [[1, 2, 3], [1, 2, 4], [1, 3, 4], [2, 3, 4]],
  )
  @test.assert_eq(
    @iter.CombinationsWithReplacement::new(combo_pool[:], k=3).iter().to_array(),
    [
      [1, 1, 1],
      [1, 1, 2],
      [1, 1, 3],
      [1, 1, 4],
      [1, 2, 2],
      [1, 2, 3],
      [1, 2, 4],
      [1, 3, 3],
      [1, 3, 4],
      [1, 4, 4],
      [2, 2, 2],
      [2, 2, 3],
      [2, 2, 4],
      [2, 3, 3],
      [2, 3, 4],
      [2, 4, 4],
      [3, 3, 3],
      [3, 3, 4],
      [3, 4, 4],
      [4, 4, 4],
    ],
  )
  @test.assert_eq(@iter.Product::new(cart_pools).iter().to_array(), [
    [1, 3, 5],
    [1, 4, 5],
    [2, 3, 5],
    [2, 4, 5],
  ])
  @test.assert_eq(@iter.Powerset::new([1, 2, 3][:]).iter().to_array(), [
    [],
    [1],
    [2],
    [3],
    [1, 2],
    [1, 3],
    [2, 3],
    [1, 2, 3],
  ])
}

///|
test "differential: windows match the reference slices" {
  let seq : Array[Int32] = [3, 1, 4, 1, 5, 9, 2, 6, 5, 3, 5]
  @test.assert_eq(@iter.windows(seq[:], 3).to_array(), [
    [3, 1, 4],
    [1, 4, 1],
    [4, 1, 5],
    [1, 5, 9],
    [5, 9, 2],
    [9, 2, 6],
    [2, 6, 5],
    [6, 5, 3],
    [5, 3, 5],
  ])
  @test.assert_eq(@iter.windows(seq[:], 11).to_array().length(), 1)
  @test.assert_eq(@iter.windows(seq[:], 12).to_array().length(), 0)
}
