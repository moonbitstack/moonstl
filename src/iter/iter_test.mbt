///|
test "permutation generators: count and order" {
  let permutations : @iter.Permutations[Int32] = @iter.Permutations::new([
    1, 2, 3,
  ])
  @test.assert_eq(permutations.iter().to_array().length(), 6)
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
  let combinations : @iter.Combinations[Int32] = @iter.Combinations::new(
    [1, 2, 3, 4],
    k=3,
  )
  @test.assert_eq(combinations.iter().to_array(), [
    [1, 2, 3],
    [1, 2, 4],
    [1, 3, 4],
    [2, 3, 4],
  ])
  let power : @iter.Powerset[Int32] = @iter.Powerset::new([1, 2, 3])
  @test.assert_eq(power.iter().to_array().length(), 8)
  let code : @iter.GrayCode = @iter.GrayCode::new(3)
  let words = code.iter().to_array()
  @test.assert_eq(words.length(), 8)
  for i in 1..<words.length() {
    let mut flips = 0
    for j in 0..<3 {
      if words[i][j] != words[i - 1][j] {
        flips = flips + 1
      }
    }
    @test.assert_eq(flips, 1)
  }
}

///|
test "lazy adaptors: chunks, windows and interleave" {
  let numbers : Array[Int32] = [1, 2, 3, 4, 5]
  @test.assert_eq(@iter.chunks(numbers.iter(), 2).to_array(), [
    [1, 2],
    [3, 4],
    [5],
  ])
  @test.assert_eq(@iter.batched(numbers.iter(), 2).to_array(), [
    [1, 2],
    [3, 4],
    [5],
  ])
  @test.assert_eq(@iter.windows_circular(numbers[:], 3).to_array().length(), 5)
  @test.assert_eq(
    @iter.interleave([1, 3][:].iter(), [2, 4][:].iter()).to_array(),
    [1, 2, 3, 4],
  )
  @test.assert_eq(
    @iter.interleave_shortest([1, 3, 5][:].iter(), [2][:].iter()).to_array(),
    [1, 2],
  )
  @test.assert_eq(
    @iter.zip_longest([1][:].iter(), [2, 3][:].iter(), fill=0, fill_b=0).to_array(),
    [(1, 2), (0, 3)],
  )
  @test.assert_eq(@iter.count(1).take(3).to_array(), [1, 2, 3])
  @test.assert_eq(
    @iter.chunk_by([1, 1, 2, 3, 3][:].iter(), (a, b) => a == b).to_array(),
    [[1, 1], [2], [3, 3]],
  )
}

///|
test "lazy adaptors: folds" {
  @test.assert_eq(
    @iter.fold_first([1, 2, 3][:].iter(), (a, b) => a + b),
    Some(6),
  )
  let empty : Array[Int32] = []
  @test.assert_eq(@iter.fold_first(empty[:].iter(), (a, b) => a + b), None)
  @test.assert_eq(
    @iter.tree_reduce([1, 2, 3, 4][:].iter(), (a, b) => a + b),
    Some(10),
  )
  @test.assert_eq(
    @iter.fold_while([1, 2, 3, 4][:].iter(), init=0, (sum, x) => {
      if x > 2 {
        Err(sum)
      } else {
        Ok(sum + x)
      }
    }),
    3,
  )
}

///|
test "windows: every contiguous run of the size, in order" {
  let run : Array[Int32] = [1, 2, 3, 4, 5]
  @test.assert_eq(@iter.windows(run[:], 1).to_array(), [[1], [2], [3], [4], [5]])
  @test.assert_eq(@iter.windows(run[:], 2).to_array(), [
    [1, 2],
    [2, 3],
    [3, 4],
    [4, 5],
  ])
  @test.assert_eq(@iter.windows(run[:], 3).to_array(), [
    [1, 2, 3],
    [2, 3, 4],
    [3, 4, 5],
  ])
  @test.assert_eq(@iter.windows(run[:], 5).to_array(), [[1, 2, 3, 4, 5]])
  @test.assert_eq(@iter.windows(run[:], 6).to_array().length(), 0)
  @test.assert_eq(@iter.windows(run[:], 0).to_array().length(), 0)
  @test.assert_eq(@iter.windows(run[:], -2).to_array().length(), 0)
  let empty : Array[Int32] = []
  @test.assert_eq(@iter.windows(empty[:], 1).to_array().length(), 0)
}

///|
test "windows: the run is read as it is, and stays as it was" {
  let run : Array[Int32] = [7, 8, 9]
  let windows = @iter.windows(run[:], 2).to_array()
  @test.assert_eq(windows, [[7, 8], [8, 9]])
  @test.assert_eq(run, [7, 8, 9])
  windows[0][0] = 0
  @test.assert_eq(run, [7, 8, 9])
  @test.assert_eq(windows[1], [8, 9])
}

///|
test "Gen::make infinite, finite, and nested generators" {
  let fib = @iter.Gen::make(async fn(y) {
    let mut a : Int32 = 0
    let mut b : Int32 = 1
    while true {
      y.yield_(a)
      let next = a + b
      a = b
      b = next
    }
  })
  @test.assert_eq(fib.take(7).to_array(), [0, 1, 1, 2, 3, 5, 8])

  let outer = @iter.Gen::make(async fn(y) {
    let inner = @iter.Gen::make(async fn(y2) {
      y2.yield_(10)
      y2.yield_(20)
    })
    for x in inner {
      y.yield_(x + 1)
    }
    y.yield_(99)
  })
  @test.assert_eq(outer.to_array(), [11, 21, 99])
}

///|
test "Gen2 bidirectional send and Done" {
  let g : @iter.Gen2[Int32, Int32, Int32] = @iter.Gen2::make(async fn(
    ctx,
    first,
  ) noraise {
    let mut acc = first
    let second = ctx.yield_(acc)
    acc = acc + second
    let third = ctx.yield_(acc)
    acc + third
  })
  @test.assert_eq(g.send(10), @iter.GenStep::Yielded(10))
  @test.assert_eq(g.send(5), @iter.GenStep::Yielded(15))
  @test.assert_eq(g.send(7), @iter.GenStep::Done(22))
  @test.assert_eq(g.is_done(), true)
  @test.assert_eq(g.send(999), @iter.GenStep::Done(22))
}

///|
test "Peekable and MultiPeek cursors" {
  let p = @iter.Peekable::new([1, 2, 3, 4][:].iter())
  @test.assert_eq(p.peek(), Some(1))
  @test.assert_eq(p.peek(), Some(1))
  @test.assert_eq(p.next_if(fn(x) { x > 5 }), None)
  @test.assert_eq(p.next_if_eq(1), Some(1))
  @test.assert_eq(p.peek(), Some(2))
  @test.assert_eq(p.iter().to_array(), [2, 3, 4])

  let mp = @iter.MultiPeek::new([10, 20, 30, 40][:].iter())
  @test.assert_eq(mp.peek(), Some(10))
  @test.assert_eq(mp.peek(), Some(20))
  @test.assert_eq(mp.peek(), Some(30))
  mp.reset_peek()
  @test.assert_eq(mp.peek(), Some(10))
  @test.assert_eq(mp.next(), Some(10))
  @test.assert_eq(mp.peek(), Some(20))
  @test.assert_eq(mp.iter().to_array(), [20, 30, 40])
}

///|
test "pairwise, tuple_windows_3, step_by, islice, kmerge_by, dedup_with_count" {
  @test.assert_eq(@iter.pairwise([1, 2, 3, 4][:].iter()).to_array(), [
    (1, 2),
    (2, 3),
    (3, 4),
  ])
  @test.assert_eq(@iter.tuple_windows_3([1, 2, 3, 4][:].iter()).to_array(), [
    (1, 2, 3),
    (2, 3, 4),
  ])
  @test.assert_eq(
    @iter.step_by([0, 1, 2, 3, 4, 5, 6][:].iter(), 2).to_array(),
    [0, 2, 4, 6],
  )
  @test.assert_eq(
    @iter.islice([0, 1, 2, 3, 4, 5, 6][:].iter(), start=1, stop=Some(6), step=2).to_array(),
    [1, 3, 5],
  )
  let s1 : Iter[Int32] = [1, 4, 7][:].iter()
  let s2 : Iter[Int32] = [2, 3, 9][:].iter()
  let s3 : Iter[Int32] = [0, 5][:].iter()
  @test.assert_eq(@iter.kmerge([s1, s2, s3][:]).to_array(), [
    0, 1, 2, 3, 4, 5, 7, 9,
  ])
  @test.assert_eq(
    @iter.dedup_with_count([1, 1, 2, 3, 3, 3][:].iter()).to_array(),
    [(2, 1), (1, 2), (3, 3)],
  )
}

///|
test "unfold, try_fold, filter_ok, flatten_ok, compress" {
  let powers = @iter.unfold((1 : Int32), fn(x) {
    if x > 16 {
      None
    } else {
      Some((x, x * 2))
    }
  })
  @test.assert_eq(powers.to_array(), [1, 2, 4, 8, 16])

  let ok_fold : Result[Int32, String] = @iter.try_fold(
    [1, 2, 3][:].iter(),
    init=(0 : Int32),
    fn(acc, x) { Ok(acc + x) },
  )
  @test.assert_eq(ok_fold, Ok(6))
  let err_fold : Result[Int32, String] = @iter.try_fold(
    [1, 2, 3][:].iter(),
    init=(0 : Int32),
    fn(acc, x) { if x == 2 { Err("stop") } else { Ok(acc + x) } },
  )
  @test.assert_eq(err_fold, Err("stop"))

  let res_seq : Array[Result[Int32, String]] = [Ok(1), Err("bad"), Ok(2)]
  @test.assert_eq(@iter.filter_ok(res_seq[:].iter()).to_array(), [1, 2])

  let nested : Array[Result[Iter[Int32], String]] = [
    Ok([1, 2][:].iter()),
    Err("boom"),
    Ok([3][:].iter()),
  ]
  @test.assert_eq(@iter.flatten_ok(nested[:].iter()).to_array(), [
    Ok(1),
    Ok(2),
    Err("boom"),
  ])

  @test.assert_eq(
    @iter.compress(
      [10, 20, 30, 40][:].iter(),
      [true, false, true, true][:].iter(),
    ).to_array(),
    [10, 30, 40],
  )
}
