///|
test "SegmentTree::last_where, max_right, min_left differential check" {
  let vals : Array[Int32] = [3, 1, 4, 1, 5, 9, 2, 6]
  let st = @tree.SegmentTree::from_array(
    vals[:],
    op=(a, b) => a + b,
    identity=0,
  )
  for target in 0..<=35 {
    // Brute-force last_where
    let mut expected_last : Int32? = None
    for i in 0..<vals.length() {
      let mut sum = 0
      for j in i..<vals.length() {
        sum = sum + vals[j]
      }
      if sum >= target {
        expected_last = Some(i)
      }
    }
    @test.assert_eq(st.last_where(fn(x) { x >= target }), expected_last)
  }
  @test.assert_eq(st.max_right(2, fn(x) { x <= 10 }), 5)
  @test.assert_eq(st.min_left(6, fn(x) { x <= 15 }), 3)
}

///|
test "ImplicitTreap insert, remove, split, merge, and lazy range reverse" {
  let t : @tree.ImplicitTreap[Int32] = @tree.ImplicitTreap::from_array(
    ([1, 2, 3, 4, 5, 6] : Array[Int32])[:],
  )
  t.reverse(1, 5)
  @test.assert_eq(t.to_array(), [1, 5, 4, 3, 2, 6])
  t.insert(3, 99)
  @test.assert_eq(t.to_array(), [1, 5, 4, 99, 3, 2, 6])
  @test.assert_eq(t[3], 99)
  @test.assert_eq(t.remove(3), Some(99))
  t.reverse(0, 6)
  @test.assert_eq(t.to_array(), [6, 2, 3, 4, 5, 1])
  let (a, b) = t.split(2)
  @test.assert_eq(a.to_array(), [6, 2])
  @test.assert_eq(b.to_array(), [3, 4, 5, 1])
  b.merge(a)
  @test.assert_eq(b.to_array(), [3, 4, 5, 1, 6, 2])
}

///|
test "SkipListOptions moonknob resolution" {
  let cfg : @tree.SkipListOptions = {
    probability: 0.5,
    max_level: 16,
    seed: 7,
  }
  let resolved = @tree.SkipListOptions::resolve(config=cfg, max_level=24)
  @test.assert_eq(resolved.probability, 0.5)
  @test.assert_eq(resolved.max_level, 24)
  @test.assert_eq(resolved.seed, 7)
}
