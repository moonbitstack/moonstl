///|
test "bloom and cuckoo options resolve via moonknob" {
  let cfg : @sketch.BloomOptions = {
    false_positive_rate: 0.005,
    growth: @sketch.Growth::Scalable,
  }
  let resolved = @sketch.BloomOptions::resolve(
    config=cfg,
    false_positive_rate=0.001,
  )
  @test.assert_eq(resolved.false_positive_rate, 0.001)
  @test.assert_eq(resolved.growth, @sketch.Growth::Scalable)
  let ccfg : @sketch.CuckooOptions = { fingerprint_bits: 16, bucket_size: 4, }
  let cres = @sketch.CuckooOptions::resolve(config=ccfg, bucket_size=8)
  @test.assert_eq(cres.fingerprint_bits, 16)
  @test.assert_eq(cres.bucket_size, 8)
}

///|
test "hyperloglog++ sparse promotion, bias correction, merge and codec" {
  let hll : @sketch.HyperLogLog[Int32] = @sketch.HyperLogLog::new(precision=12)
  assert_true(hll.is_sparse_mode())
  for i in 0..<100 {
    hll.add(i)
  }
  assert_true(hll.is_sparse_mode())
  let small_est = hll.estimate()
  assert_true(small_est >= 90.0 && small_est <= 112.0)
  // Promote to dense by inserting enough unique items.
  for i in 100..<25000 {
    hll.add(i)
  }
  assert_false(hll.is_sparse_mode())
  let big_est = hll.estimate()
  let rel_err = (big_est - 25000.0).abs() / 25000.0
  // Standard error for p=12 (m=4096) is 1.04 / 64 ~= 1.625%; 4*sigma ~= 6.5%.
  assert_true(rel_err < 0.065)
  // Round-trip encode/decode preserves exact estimate.
  let decoded : @sketch.HyperLogLog[Int32] = @sketch.HyperLogLog::decode(
    hll.encode()[:],
  )
  @test.assert_eq(decoded.estimate(), hll.estimate())
  // Sparse + sparse and sparse + dense commutative merge.
  let a : @sketch.HyperLogLog[Int32] = @sketch.HyperLogLog::new(precision=10)
  let b : @sketch.HyperLogLog[Int32] = @sketch.HyperLogLog::new(precision=10)
  for i in 0..<50 {
    a.add(i)
  }
  for i in 25..<80 {
    b.add(i)
  }
  let ab = a.copy()
  ab.merge(b)
  let ba = b.copy()
  ba.merge(a)
  @test.assert_eq(ab.estimate(), ba.estimate())
  assert_true(ab.estimate() >= 72.0 && ab.estimate() <= 88.0)
}

///|
test "xor8 and xor16 zero false negatives, fpr and codec" {
  let keys : Array[Int32] = []
  for i in 0..<2000 {
    keys.push(i)
  }
  let x8 = @sketch.Xor8::from_array(keys[:], seed=7)
  @test.assert_eq(x8.length(), 2000)
  for k in keys {
    assert_true(x8.contains(k))
  }
  let mut fp8 = 0
  for q in 10000..<14000 {
    if x8.contains(q) {
      fp8 = fp8 + 1
    }
  }
  // Expected ~0.39% (~15.6 / 4000); assert well under 1.2%.
  assert_true(fp8 < 48)
  assert_true(x8.bits_per_key() < 10.5)
  let x8d : @sketch.Xor8[Int32] = @sketch.Xor8::decode(x8.encode()[:])
  for k in 0..<50 {
    assert_true(x8d.contains(k))
  }
  let x16 = @sketch.Xor16::from_array(keys[:], seed=7)
  for k in keys {
    assert_true(x16.contains(k))
  }
  let mut fp16 = 0
  for q in 10000..<14000 {
    if x16.contains(q) {
      fp16 = fp16 + 1
    }
  }
  assert_true(fp16 <= 3)
  let x16d : @sketch.Xor16[Int32] = @sketch.Xor16::decode(x16.encode()[:])
  @test.assert_eq(x16d.length(), 2000)
  assert_true(x16d.contains(1234))
}

///|
test "binary fuse 8 and 16 zero false negatives, density and codec" {
  let keys : Array[Int32] = []
  for i in 0..<5000 {
    keys.push(i * 3 + 1)
  }
  let f8 = @sketch.BinaryFuse8::from_array(keys[:], seed=11)
  @test.assert_eq(f8.length(), 5000)
  for k in keys {
    assert_true(f8.contains(k))
  }
  let mut fp = 0
  for q in 0..<5000 {
    if f8.contains(q * 3) {
      fp = fp + 1
    }
  }
  assert_true(fp < 55)
  assert_true(f8.bits_per_key() < 11.5)
  let f8d : @sketch.BinaryFuse8[Int32] = @sketch.BinaryFuse8::decode(
    f8.encode()[:],
  )
  assert_true(f8d.contains(keys[0]))
  assert_true(f8d.contains(keys[4999]))
  let f16 = @sketch.BinaryFuse16::from_array(keys[:], seed=11)
  for k in keys {
    assert_true(f16.contains(k))
  }
  let f16d : @sketch.BinaryFuse16[Int32] = @sketch.BinaryFuse16::decode(
    f16.encode()[:],
  )
  @test.assert_eq(f16d.length(), 5000)
  assert_true(f16d.contains(keys[2500]))
}

///|
test "ddsketch relative error across 6 orders of magnitude and merge" {
  let dd = @sketch.DDSketch::new(alpha=0.01, max_bins=2048)
  let values : Array[Double] = []
  // 1000 values spanning 1e-2 to 1e4 (6 orders of magnitude).
  for i in 0..<1000 {
    let frac = i.to_double() / 999.0
    let v = @math.pow(10.0, -2.0 + 6.0 * frac)
    values.push(v)
    dd.add(v)
  }
  values.sort()
  for q in [0.5, 0.9, 0.99, 0.999] {
    let idx = (q * 999.0).to_int()
    let truth = values[idx]
    let est = dd.quantile(q).unwrap()
    let rel = (est - truth).abs() / truth
    assert_true(rel <= 0.015)
  }
  // Commutative merge & negative/zero values + encode/decode round-trip.
  let a = @sketch.DDSketch::new(alpha=0.02)
  let b = @sketch.DDSketch::new(alpha=0.02)
  a.add(-100.0)
  a.add(0.0)
  a.add(50.0)
  b.add(-20.0)
  b.add(200.0)
  b.add(1000.0)
  let ab = a.copy()
  ab.merge(b)
  let ba = b.copy()
  ba.merge(a)
  @test.assert_eq(ab.count(), 6.0)
  @test.assert_eq(ab.quantile(0.5), ba.quantile(0.5))
  @test.assert_eq(ab.min(), Some(-100.0))
  @test.assert_eq(ab.max(), Some(1000.0))
  let rt = @sketch.DDSketch::decode(ab.encode()[:])
  @test.assert_eq(rt.count(), 6.0)
  @test.assert_eq(rt.quantile(0.9), ab.quantile(0.9))
}
