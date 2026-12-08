///|
#derive(Eq, Debug)
priv struct SelfRef {
  me : @seq.ArenaId[SelfRef]
  label : String
}

///|
test "arena allocation, indexed lookup, set, and iteration" {
  let arena : @seq.Arena[String] = @seq.Arena::from_array(["alpha", "beta"])
  let c = arena.alloc("gamma")
  @test.assert_eq(arena.length(), 3)
  @test.assert_eq(arena.is_empty(), false)
  let a : @seq.ArenaId[String] = @seq.ArenaId::from_index(0)
  @test.assert_eq(a.index(), 0)
  @test.assert_eq(arena.get(a), Some("alpha"))
  @test.assert_eq(arena.at(c), "gamma")
  @test.assert_eq(arena.set(a, "ALPHA"), true)
  @test.assert_eq(arena.at(a), "ALPHA")

  let oob : @seq.ArenaId[String] = @seq.ArenaId::from_index(99)
  @test.assert_eq(arena.contains(oob), false)
  @test.assert_eq(arena.get(oob), None)
  @test.assert_eq(arena.set(oob, "x"), false)

  let pairs : Array[(Int32, String)] = []
  for id, v in arena.iter2() {
    pairs.push((id.index(), v))
  }
  @test.assert_eq(pairs, [(0, "ALPHA"), (1, "beta"), (2, "gamma")])
  @test.assert_eq(arena.as_view().to_owned(), ["ALPHA", "beta", "gamma"])

  let dup = arena.copy()
  let _ = dup.alloc("delta")
  @test.assert_eq(arena.length(), 3)
  @test.assert_eq(dup.length(), 4)
  dup.clear()
  @test.assert_eq(dup.is_empty(), true)
}

///|
test "arena alloc_with binds self handle and refuses negative indices" {
  let arena : @seq.Arena[SelfRef] = @seq.Arena::new(capacity=4)
  let id = arena.alloc_with(me => { me, label: "node-0", })
  @test.assert_eq(arena.at(id).me, id)
  @test.assert_eq(arena.at(id).label, "node-0")

  let neg : Result[Unit, Int32] = try {
    let _ : @seq.ArenaId[Int32] = @seq.ArenaId::from_index(-1)
    Ok(())
  } catch {
    @spec.Refused::Capacity(got~) => Err(got)
    _ => Err(-999)
  }
  @test.assert_eq(neg, Err(-1))

  let json_id : @seq.ArenaId[Int32] = @json.from_json(@json.Json::number(3.0))
  @test.assert_eq(json_id.index(), 3)
  @test.assert_eq(json_id.to_json(), @json.Json::number(3.0))
}
