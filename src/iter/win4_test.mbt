///|
test "tuple_windows_4 yields overlapping 4-tuples lazily" {
  let run : Array[Int32] = [1, 2, 3, 4, 5, 6]
  @test.assert_eq(@iter.tuple_windows_4(run.iter()).to_array(), [
    (1, 2, 3, 4),
    (2, 3, 4, 5),
    (3, 4, 5, 6),
  ])
  let short : Array[Int32] = [1, 2, 3]
  @test.assert_eq(@iter.tuple_windows_4(short.iter()).to_array(), [])
}
