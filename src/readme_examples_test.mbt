// The examples in README.md, kept here so that a change to an interface breaks
// the build instead of the documentation.

///|
test "readme: index map" {
  let map : @map.IndexMap[String, Int32] = @map.IndexMap::new()
  let _ = map.set("a", 1)
  let _ = map.set("b", 2)
  @test.assert_eq(map.get_index(1), Some(("b", 2)))
  @test.assert_eq(map.get_index_of("a"), Some(0))
}

///|
test "readme: order and position" {
  let map : @map.IndexMap[Int32, String] = @map.IndexMap::new()
  let _ = map.set(3, "three")
  let _ = map.set(1, "one")
  @test.assert_eq(map.keys().to_array(), [3, 1])
  map.sort_keys()
  @test.assert_eq(map.keys().to_array(), [1, 3])
  let _ = map.swap_remove(1)
  @test.assert_eq(map.to_array(), [(3, "three")])
}

///|
test "readme: egraph saturation and extraction" {
  let eg : @egraph.EGraph[String] = @egraph.EGraph::new()
  let x = eg.add(@egraph.ENode::leaf("x"))
  let two = eg.add(@egraph.ENode::leaf("2"))
  let mul = eg.add(@egraph.ENode::new("*", [x, two]))
  let expr = eg.add(@egraph.ENode::new("/", [mul, two]))
  let rules : Array[@egraph.Rewrite[String]] = [
    @egraph.Rewrite::new(
      "mul2",
      PApp("*", [PVar(0), PApp("2", [])]),
      PApp("<<", [PVar(0), PApp("1", [])]),
    ),
    @egraph.Rewrite::new(
      "cancel",
      PApp("/", [PApp("<<", [PVar(0), PApp("1", [])]), PApp("2", [])]),
      PVar(0),
    ),
  ]
  @test.assert_eq(eg.saturate(rules[:]), true)
  @test.assert_eq(eg.equiv(expr, x), true)
}

///|
test "readme: algorithms" {
  let run : Array[Int32] = [5, 1, 4, 2]
  @test.assert_eq(@algo.bisect_left(@algo.sorted(run[:]), 4), 2)
  @algo.nth_element_in_place(run, 1)
  @test.assert_eq(run[1], 2)
  @test.assert_eq(@iter.chunks(run.iter(), 2).to_array().length(), 2)
}

///|
test "readme: combinatorics" {
  let pairs : @iter.Permutations[Int32] = @iter.Permutations::new(
    [1, 2, 3],
    length=2,
  )
  @test.assert_eq(pairs.iter().to_array(), [
    [1, 2],
    [1, 3],
    [2, 1],
    [2, 3],
    [3, 1],
    [3, 2],
  ])
}

///|
test "readme: refusal" {
  let built : Result[Unit, Int32] = try {
    let ring : @seq.RingBuffer[Int32] = @seq.RingBuffer::new(capacity=0)
    let _ = ring
    Ok(())
  } catch {
    @spec.Refused::Capacity(got~) => Err(got)
    _ => Err(-1)
  }
  @test.assert_eq(built, Err(0))
}

///|
test "readme: handles" {
  let slots : @seq.SlotMap[String] = @seq.SlotMap::new()
  let first = slots.insert("a")
  let _ = slots.remove(first)
  let _ = slots.insert("b")
  @test.assert_eq(slots.get(first), None)
  @test.assert_eq(slots.length(), 1)
}

///|
test "readme: index heap" {
  let heap : @heap.IndexHeap[Int32] = @heap.IndexHeap::new()
  let handle = heap.insert(9)
  let _ = heap.insert(4)
  let _ = heap.update(handle, 1)
  @test.assert_eq(heap.pop(), Some(1))
}

///|
test "readme: segment tree" {
  let tree : @tree.SegmentTree[Int32] = @tree.SegmentTree::from_array(
    [3, 1, 4, 1, 5],
    op=(a : Int32, b : Int32) => a + b,
    identity=0,
  )
  @test.assert_eq(tree.query(1, 4), 6)
}

///|
test "readme: hyperloglog" {
  let log : @sketch.HyperLogLog[Int32] = @sketch.HyperLogLog::new(precision=12)
  for i in 0..<1000 {
    log.add(i)
  }
  let estimate = log.estimate()
  @test.assert_eq(estimate > 900.0 && estimate < 1100.0, true)
}

///|
test "readme: suffix automaton" {
  let automaton : @text.SuffixAutomaton = @text.SuffixAutomaton::new("banana")
  @test.assert_eq(automaton.count_occurrences("ana"), 2)
}

///|
test "readme: iter generators and fn transducers" {
  let evens = @iter.Gen::make(async fn(y) {
    let mut i : Int32 = 0
    while i < 6 {
      if i % 2 == 0 {
        y.yield_(i)
      }
      i = i + 1
    }
  })
  let xf = @fn.mapping(fn(x : Int32) { x * 10 }).and_then(@fn.taking(2))
  @test.assert_eq(@fn.transduce_iter_array(evens, xf), [0, 20])
}
