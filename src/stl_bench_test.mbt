// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "bench RingBuffer push_back and index" (b : @bench.T) {
  let rb : @seq.RingBuffer[Int32] = @seq.RingBuffer::new(capacity=64) catch {
    e => abort(e.to_string())
  }
  for i = 0; i < 64; i = i + 1 {
    ignore(rb.push_back(i))
  }
  b.bench(fn() {
    let mut sum = 0
    for i = 0; i < 64; i = i + 1 {
      sum = sum + rb[i]
    }
    b.keep(sum)
  })
}

///|
test "bench IndexMap lookup and set" (b : @bench.T) {
  let m : @map.IndexMap[Int32, Int32] = @map.IndexMap::new()
  for i = 0; i < 32; i = i + 1 {
    m[i] = i * 3
  }
  b.bench(fn() {
    let mut acc = 0
    for i = 0; i < 32; i = i + 1 {
      acc = acc + m[i]
    }
    b.keep(acc)
  })
}

///|
test "bench Lens modify" (b : @bench.T) {
  let lens : @fn.Lens[(Int32, Int32), Int32] = @fn.Lens::new(
    get=fn(p) { p.0 },
    set=fn(p, v) { (v, p.1) },
  )
  let init : (Int32, Int32) = (1, 2)
  b.bench(fn() { b.keep(lens.modify(init, fn(x) { x + 1 })) })
}
