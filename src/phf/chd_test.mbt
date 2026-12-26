///|
test "PhfMap and PhfOrderedMap bracket indexing and CHD Minimal load factor 1.0" {
  let b : @phf.PhfBuilder[Int32, Int32] = @phf.PhfBuilder::new(
    phf_options=@phf.PhfOptions::resolve(build=@phf.PhfBuild::Minimal, seed=7),
  )
  let n = 1000
  for i in 0..<n {
    b.entry(i * 13 + 5, i)
  }
  let m = b.build()
  // Exact minimal load factor 1.0!
  @test.assert_eq(m.layout().table_len, n)
  @test.assert_eq(m.length(), n)
  for i in 0..<n {
    @test.assert_eq(m[i * 13 + 5], i)
  }
  @test.assert_eq(m.get(-1), None)

  let b2 : @phf.PhfBuilder[String, Int32] = @phf.PhfBuilder::new(phf_options={
    build: @phf.PhfBuild::Minimal,
    seed: 3,
  })
  b2.entry("alpha", 10)
  b2.entry("beta", 20)
  b2.entry("gamma", 30)
  let om = b2.build_ordered()
  @test.assert_eq(om["alpha"], 10)
  @test.assert_eq(om["gamma"], 30)
  @test.assert_eq(om.index("beta"), Some(1))
}
