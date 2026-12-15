///|
test "Monoid laws: identity and associativity" {
  let a : Int32 = 7
  let b : Int32 = -3
  let c : Int32 = 19
  @test.assert_eq(@spec.Monoid::combine(@spec.Monoid::empty(), a), a)
  @test.assert_eq(@spec.Monoid::combine(a, @spec.Monoid::empty()), a)
  @test.assert_eq(
    @spec.Monoid::combine(@spec.Monoid::combine(a, b), c),
    @spec.Monoid::combine(a, @spec.Monoid::combine(b, c)),
  )
  let s1 : String = "moon"
  let s2 : String = "stl"
  @test.assert_eq(@spec.Monoid::combine(@spec.Monoid::empty(), s1), s1)
  @test.assert_eq(@spec.Monoid::combine(s1, s2), "moonstl")
  @test.assert_eq(
    @spec.reduce_with(@spec.StepFold::from_array(([1, 2, 3, 4] : Array[Int32]))),
    10,
  )
}

///|
test "fold_steps early exit stops reading source" {
  let mut pulled = 0
  let it = Iter::Iter(fn() {
    pulled = pulled + 1
    if pulled <= 10 {
      Some(pulled)
    } else {
      None
    }
  })
  let res = @spec.fold_steps(@spec.StepFold::from_iter(it), init=(0 : Int32), fn(
    acc,
    x,
  ) {
    let next = acc + x
    if next >= 6 {
      @spec.StepResult::Stop(next)
    } else {
      @spec.StepResult::Continue(next)
    }
  })
  @test.assert_eq(res, 6)
  @test.assert_eq(pulled, 3)
}

///|
test "Transducer composition associativity and state isolation" {
  let xf1 : @spec.Transducer[Int32, Int32] = @spec.Transducer::filtering(fn(x) {
    x % 2 == 0
  })
  let xf2 : @spec.Transducer[Int32, Int32] = @spec.Transducer::mapping(fn(x) {
    x * 10
  })
  let xf3 : @spec.Transducer[Int32, Int32] = @spec.Transducer::taking(2)

  let left = xf1.and_then(xf2).and_then(xf3)
  let right = xf1.and_then(xf2.and_then(xf3))
  let src = @spec.StepFold::from_array(([1, 2, 3, 4, 5, 6] : Array[Int32]))

  // Reusing `left` twice must yield identical results (no leaked `taking` counter).
  @test.assert_eq(@spec.transduce_array(src, left), [20, 40])
  @test.assert_eq(@spec.transduce_array(src, left), [20, 40])
  @test.assert_eq(@spec.transduce_array(src, right), [20, 40])
}

///|
test "Transducer stateful stages and flat_mapping early exit" {
  let src = @spec.StepFold::from_array(
    ([1, 1, 2, 2, 2, 3, 4, 4] : Array[Int32]),
  )
  let dedup_drop = @spec.Transducer::dropping(1).and_then(
    @spec.Transducer::dedup_by(fn(a, b) { a == b }),
  )
  @test.assert_eq(@spec.transduce_array(src, dedup_drop), [1, 2, 3, 4])

  let mut pulled = 0
  let inf = Iter::Iter(fn() {
    pulled = pulled + 1
    Some(pulled)
  })
  let flat_take = @spec.Transducer::flat_mapping(fn(x : Int32) {
    @spec.StepFold::from_array(([x, x * 10] : Array[Int32]))
  }).and_then(@spec.Transducer::taking(5))
  let collected = @spec.transduce_iter_array(inf, flat_take)
  @test.assert_eq(collected, [1, 10, 2, 20, 3])
  @test.assert_eq(pulled, 3)
}
