///|
/// The cartesian product of several runs, rightmost pool varying fastest, the
/// order `itertools.product` uses.
///
/// ```mbt check
/// test {
///   let pools : Array[ArrayView[Int32]] = [[1, 2][:], [3, 4][:]]
///   let product : @iter.Product[Int32] = @iter.Product::new(pools)
///   @test.assert_eq(product.iter().to_array(), [[1, 3], [1, 4], [2, 3], [2, 4]])
/// }
/// ```
pub struct Product[T] {
  pools : Array[Array[T]]
  digits : Array[Int32]
  mut started : Bool
  mut done : Bool
}

///|
/// A generator of the Cartesian product of the pools, the last pool varying fastest, as Python's `itertools.product` produces it.
pub fn[T] Product::new(pools : ArrayView[ArrayView[T]]) -> Product[T] {
  let copied : Array[Array[T]] = []
  let digits : Array[Int32] = []
  let mut empty = false
  for pool in pools {
    let items = pool.to_owned()
    if items.length() == 0 {
      empty = true
    }
    copied.push(items)
    digits.push(0)
  }
  { pools: copied, digits, started: false, done: empty, }
}

///|
/// The next tuple of the product, or `None` once every tuple has been produced.
pub fn[T] Product::next(self : Product[T]) -> Array[T]? {
  if self.done {
    return None
  }
  if !self.started {
    self.started = true
    let first : Array[T] = []
    for i, pool in self.pools {
      first.push(pool[self.digits[i]])
    }
    return Some(first)
  }
  let mut i = self.digits.length() - 1
  while i >= 0 {
    self.digits[i] = self.digits[i] + 1
    if self.digits[i] < self.pools[i].length() {
      let result : Array[T] = []
      for j, pool in self.pools {
        result.push(pool[self.digits[j]])
      }
      return Some(result)
    }
    self.digits[i] = 0
    i = i - 1
  }
  self.done = true
  None
}

///|
/// The product as a lazy iterator.
pub fn[T] Product::iter(self : Product[T]) -> Iter[Array[T]] {
  Iter::Iter(() => self.next())
}

///|
/// Every subset, shortest first: the order
/// `chain.from_iterable(combinations(s, r) for r in range(len(s) + 1))` gives.
///
/// ```mbt check
/// test {
///   let powerset : @iter.Powerset[Int32] = @iter.Powerset::new([1, 2])
///   @test.assert_eq(powerset.iter().to_array(), [[], [1], [2], [1, 2]])
/// }
/// ```
pub struct Powerset[T] {
  mut inner : Combinations[T]
  pool : Array[T]
  mut size : Int32
}

///|
/// A generator of every subset of `pool`, ordered by size and then by position, as Python's `itertools.combinations` walks one size at a time.
pub fn[T] Powerset::new(pool : ArrayView[T]) -> Powerset[T] {
  let items = pool.to_owned()
  { inner: Combinations::new(items[:], k=0), pool: items, size: 0, }
}

///|
/// The next subset, or `None` once every subset has been produced.
pub fn[T] Powerset::next(self : Powerset[T]) -> Array[T]? {
  while true {
    match self.inner.next() {
      Some(subset) => return Some(subset)
      None => {
        self.size = self.size + 1
        if self.size > self.pool.length() {
          return None
        }
        self.inner = Combinations::new(self.pool[:], k=self.size)
      }
    }
  }
  None
}

///|
/// The subsets as a lazy iterator.
pub fn[T] Powerset::iter(self : Powerset[T]) -> Iter[Array[T]] {
  Iter::Iter(() => self.next())
}

///|
/// The reflected binary code over `bits` positions: consecutive words differ in
/// exactly one bit, and the first is all zeroes.
///
/// ```mbt check
/// test {
///   let code : @iter.GrayCode = @iter.GrayCode::new(2)
///   @test.assert_eq(code.iter().take(4).to_array(), [
///     [false, false],
///     [false, true],
///     [true, true],
///     [true, false],
///   ])
/// }
/// ```
pub struct GrayCode {
  bits : Int32
  mut step : Int32
  mut done : Bool
}

///|
/// A generator of the `bits`-wide Gray code, starting at all zeros.
pub fn GrayCode::new(bits : Int32) -> GrayCode {
  { bits: if bits < 0 { 0 } else { bits }, step: 0, done: false, }
}

///|
/// The next code word, or `None` once all `2^bits` words have been produced; each step flips one bit.
pub fn GrayCode::next(self : GrayCode) -> Array[Bool]? {
  if self.done {
    return None
  }
  if self.bits >= 31 {
    self.done = true
    return None
  }
  let total = 1 << self.bits
  if self.step >= total {
    self.done = true
    return None
  }
  let word = self.step ^ (self.step >> 1)
  let result : Array[Bool] = []
  for i in 0..<self.bits {
    let bit = (word >> (self.bits - 1 - i)) & 1
    result.push(bit == 1)
  }
  self.step = self.step + 1
  Some(result)
}

///|
/// The code words as a lazy iterator.
pub fn GrayCode::iter(self : GrayCode) -> Iter[Array[Bool]] {
  Iter::Iter(() => self.next())
}
