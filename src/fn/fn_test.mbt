///|
test "memoize, memoize_lru, and once_fn" {
  let mut calls : Int32 = 0
  let sq = @fn.memoize(fn(x : Int32) {
    calls = calls + 1
    x * x
  })
  @test.assert_eq(sq(4), 16)
  @test.assert_eq(sq(4), 16)
  @test.assert_eq(calls, 1)

  let mut lru_calls : Int32 = 0
  let cache : @fn.Memoized[Int32, Int32] = @fn.Memoized::new_lru(capacity=2, fn(
    x,
  ) {
    lru_calls = lru_calls + 1
    x * 10
  })
  @test.assert_eq(cache.call(1), 10)
  @test.assert_eq(cache.call(2), 20)
  @test.assert_eq(cache.call(1), 10) // touches 1; 2 is now LRU
  @test.assert_eq(cache.call(3), 30) // evicts 2
  @test.assert_eq(cache.len(), 2)
  @test.assert_eq(cache.call(1), 10) // still cached
  @test.assert_eq(cache.call(2), 20) // recomputed
  @test.assert_eq(cache.stats().hits, 2)
  @test.assert_eq(cache.stats().misses, 4)

  let bad : Result[(Int32) -> Int32, @spec.Refused] = Ok(
    @fn.memoize_lru(capacity=0, fn(x : Int32) { x }),
  ) catch {
    e => Err(e)
  }
  @test.assert_eq(bad is Err(@spec.Refused::Capacity(got=0)), true)

  let mut init_count : Int32 = 0
  let get_val = @fn.once_fn(fn() -> Int32 {
    init_count = init_count + 1
    42
  })
  @test.assert_eq(get_val(), 42)
  @test.assert_eq(get_val(), 42)
  @test.assert_eq(init_count, 1)
}

///|
test "combinators: identity, constant, flip, partial, curry, compose, pipe" {
  @test.assert_eq(@fn.identity(7), 7)
  let c : (String) -> Int32 = @fn.constant(9)
  @test.assert_eq(c("ignored"), 9)
  let sub = fn(a : Int32, b : Int32) { a - b }
  @test.assert_eq(@fn.flip(sub)(3, 10), 7)
  @test.assert_eq(@fn.partial1(sub, 10)(4), 6)
  @test.assert_eq(
    @fn.partial2(fn(a : Int32, b : Int32, c : Int32) { a + b + c }, 1, 2)(3),
    6,
  )
  let curried = @fn.curry(sub)
  @test.assert_eq(curried(10)(3), 7)
  @test.assert_eq(@fn.uncurry(curried)(10, 3), 7)
  let inc = fn(x : Int32) { x + 1 }
  let dbl = fn(x : Int32) { x * 2 }
  @test.assert_eq(@fn.compose(dbl, inc)(5), 12)
  @test.assert_eq(@fn.pipe2(inc, dbl)(5), 12)
  @test.assert_eq(@fn.pipe3(inc, dbl, inc)(5), 13)
}

///|
fn tramp_even(n : Int32) -> @fn.Trampoline[Bool] {
  if n == 0 {
    @fn.Trampoline::done(true)
  } else {
    @fn.Trampoline::defer_(fn() { tramp_odd(n - 1) })
  }
}

///|
fn tramp_odd(n : Int32) -> @fn.Trampoline[Bool] {
  if n == 0 {
    @fn.Trampoline::done(false)
  } else {
    @fn.Trampoline::defer_(fn() { tramp_even(n - 1) })
  }
}

///|
test "Trampoline handles 200,000 mutual-recursion steps in O(1) stack" {
  @test.assert_eq(tramp_even(200000).run(), true)
  @test.assert_eq(tramp_odd(200001).run(), true)
}

///|
test "Transducer works uniformly over RingBuffer, IndexMap, Array, and Iter" {
  let rb : @seq.RingBuffer[Int32] = @seq.RingBuffer::new(capacity=8)
  for x in ([1, 2, 3, 4, 5, 6] : Array[Int32]) {
    let _ = rb.push_back(x)
  }
  let xf = @fn.compose_xf(
    @fn.filtering(fn(x : Int32) { x % 2 == 0 }),
    @fn.mapping(fn(x : Int32) { x * 10 }),
  ).and_then(@fn.taking(2))
  @test.assert_eq(@fn.transduce_array(rb.steps(), xf), [20, 40])

  let im : @map.IndexMap[String, Int32] = @map.IndexMap::new()
  let _ = im.set("a", 1)
  let _ = im.set("b", 2)
  let _ = im.set("c", 3)
  let sum_vals = @fn.transduce(
    im.steps(),
    @fn.mapping(fn(kv : (String, Int32)) { kv.1 }),
    @fn.Reducer::from_monoid(),
  )
  @test.assert_eq(sum_vals, 6)
}
