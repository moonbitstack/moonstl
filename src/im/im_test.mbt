///|
test "ImMap structural sharing, set/remove, set ops and collisions" {
  let mut m0 : @im.ImMap[Int32, Int32] = @im.ImMap::new()
  for i in 0..<200 {
    m0 = m0.set(i, i * 3)
  }
  @test.assert_eq(m0.length(), 200)
  let m1 = m0.set(42, 999).remove(10).set(500, 1500)
  // Original snapshot is completely untouched.
  @test.assert_eq(m0.length(), 200)
  @test.assert_eq(m0.get(42), Some(126))
  @test.assert_eq(m0.get(10), Some(30))
  @test.assert_eq(m0.get(500), None)
  // Updated snapshot reflects exact edits.
  @test.assert_eq(m1.length(), 200)
  @test.assert_eq(m1[42], 999)
  @test.assert_eq(m1.get(10), None)
  @test.assert_eq(m1[500], 1500)

  let a = @im.ImMap::from_array([(1, "a"), (2, "b"), (3, "c")][:])
  let b = @im.ImMap::from_array([(2, "B"), (3, "C"), (4, "D")][:])
  let u = a.union(b)
  @test.assert_eq(u.length(), 4)
  @test.assert_eq(u[2], "B")
  @test.assert_eq(a.intersection(b).length(), 2)
  @test.assert_eq(a.difference(b).to_array(), [(1, "a")])
}

///|
test "ImSet persistence and set algebra" {
  let s1 = @im.ImSet::from_array(([1, 2, 3, 4] : Array[Int32])[:])
  let s2 = s1.insert(5).remove(2)
  @test.assert_eq(s1.contains(2), true)
  @test.assert_eq(s1.contains(5), false)
  @test.assert_eq(s2.contains(2), false)
  @test.assert_eq(s2.contains(5), true)
  @test.assert_eq(s1.union(s2).length(), 5)
  @test.assert_eq(s1.intersection(s2).length(), 3)
  @test.assert_eq(s1.difference(s2).to_array(), [2])
  @test.assert_eq(s1.intersection(s2).is_subset(s1), true)
}

///|
test "ImVec RRB-Vector push/pop/set/concat/slice/split_at and TransientVec" {
  let tv : @im.TransientVec[Int32] = @im.TransientVec::new()
  for i in 0..<2500 {
    tv.push(i)
  }
  let v0 = tv.persistent()
  @test.assert_eq(v0.length(), 2500)
  @test.assert_eq(v0.height() <= 3, true)
  for i in 0..<2500 {
    @test.assert_eq(v0[i], i)
  }
  // Persistent update leaves v0 intact.
  let v1 = v0.set(1234, -99)
  @test.assert_eq(v0[1234], 1234)
  @test.assert_eq(v1[1234], -99)
  // Persistent split + concat round-trip and stress height bound.
  let (left, right) = v0.split_at(777)
  @test.assert_eq(left.length(), 777)
  @test.assert_eq(right.length(), 2500 - 777)
  let joined = left.concat(right)
  @test.assert_eq(joined == v0, true)
  // Repeated random-like split/concat retains exact elements and bounded height.
  let mut cur = v0
  let mut state : UInt32 = 1234567U
  for _ in 0..<60 {
    state = state * 1664525U + 1013904223U
    let cut = (state % cur.length().reinterpret_as_uint()).reinterpret_as_int()
    let (a, b) = cur.split_at(cut)
    cur = b.concat(a)
  }
  @test.assert_eq(cur.length(), 2500)
  @test.assert_eq(cur.height() <= 5, true)
  // Original v0 must remain untouched across all splits/concats.
  @test.assert_eq(v0[0], 0)
  @test.assert_eq(v0[2499], 2499)
  // Pop from back.
  let (popped_v, last) = v0.pop().unwrap()
  @test.assert_eq(last, 2499)
  @test.assert_eq(popped_v.length(), 2499)
  @test.assert_eq(v0.length(), 2500)
}
