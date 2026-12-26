///|
test "in_place_merge allocation-free stability and correctness" {
  let a : Array[Int32] = [1, 3, 5, 7, 9, 2, 4, 6, 8, 10]
  @algo.in_place_merge(a, mid=5)
  @test.assert_eq(a, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])

  let pairs : Array[(Int32, Int32)] = [
    (1, 0),
    (2, 0),
    (2, 1),
    (4, 0),
    (1, 2),
    (2, 2),
    (3, 0),
  ]
  @algo.in_place_merge_by(pairs, mid=4, cmp=fn(x, y) { x.0.compare(y.0) })
  @test.assert_eq(pairs, [
    (1, 0),
    (1, 2),
    (2, 0),
    (2, 1),
    (2, 2),
    (3, 0),
    (4, 0),
  ])
}
