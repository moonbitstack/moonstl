// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "seq and map bracket indexing and slice aliases" {
  // Arena
  let arena : @seq.Arena[String] = @seq.Arena::new()
  let id = arena.alloc("a")
  assert_eq(arena[id], "a")
  arena[id] = "b"
  assert_eq(arena[id], "b")

  // RingBuffer
  let rb : @seq.RingBuffer[Int32] = @seq.RingBuffer::from_array(capacity=4, [
    10, 20, 30, 40,
  ])
  assert_eq(rb[1], 20)
  rb[1] = 25
  assert_eq(rb[1], 25)
  assert_eq(rb[1:3], [25, 30])

  // GapBuffer
  let gb : @seq.GapBuffer[Int32] = @seq.GapBuffer::from_array([1, 2, 3, 4])
  assert_eq(gb[2], 3)
  gb[2] = 30
  assert_eq(gb[1:4], [2, 30, 4])

  // BitVec
  let bv = @seq.BitVec::new()
  for _i = 0; _i < 4; _i = _i + 1 {
    bv.push(false)
  }
  bv[2] = true
  assert_eq(bv[2], true)

  // Slab, SlotMap, DenseSlotMap
  let slab : @seq.Slab[String] = @seq.Slab::new()
  let si = slab.insert("s0")
  assert_eq(slab[si], "s0")
  slab[si] = "s1"
  assert_eq(slab[si], "s1")

  let sm : @seq.SlotMap[Int32] = @seq.SlotMap::new()
  let sk = sm.insert(7)
  assert_eq(sm[sk], 7)
  sm[sk] = 8
  assert_eq(sm[sk], 8)

  let dm : @seq.DenseSlotMap[Int32] = @seq.DenseSlotMap::new()
  let dk = dm.insert(9)
  assert_eq(dm[dk], 9)
  dm[dk] = 10
  assert_eq(dm[dk], 10)

  // IndexMap, BiMap, ChainMap, Counter, DefaultMap, FlatMap
  let im : @map.IndexMap[String, Int32] = @map.IndexMap::new()
  im["k"] = 42
  assert_eq(im["k"], 42)

  let bm : @map.BiMap[String, Int32] = @map.BiMap::new()
  bm["x"] = 1
  assert_eq(bm["x"], 1)

  let cm : @map.ChainMap[String, Int32] = @map.ChainMap::new([{ "a": 5 }])
  cm["b"] = 6
  assert_eq(cm["a"], 5)
  assert_eq(cm["b"], 6)

  let cnt : @map.Counter[String] = @map.Counter::new()
  cnt["hits"] = 3
  assert_eq(cnt["hits"], 3)
  assert_eq(cnt["miss"], 0)

  let defm : @map.DefaultMap[String, Int32] = @map.DefaultMap::new(factory=fn(
    _ : String,
  ) {
    99
  })
  assert_eq(defm["auto"], 99)
  defm["auto"] = 100
  assert_eq(defm["auto"], 100)

  let fm : @map.FlatMap[String, Int32] = @map.FlatMap::new()
  fm["m"] = 11
  assert_eq(fm["m"], 11)
}
