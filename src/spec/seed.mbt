///|
/// The deterministic process-wide default hash seed every hashed container starts
/// from when no explicit `hash_seed` is passed. Pass an explicit `hash_seed`
/// (or derive one via `hash_seed_from`) when per-run randomized layout is needed.
///
/// ```mbt check
/// test {
///   let a = @spec.hash_seed()
///   let b = @spec.hash_seed()
///   @test.assert_eq(a, b)
/// }
/// ```
pub fn hash_seed() -> Int32 {
  match seed_state.value {
    Some(seed) => seed
    None => {
      let seed = hash_seed_from(b"moonstl")
      seed_state.value = Some(seed)
      seed
    }
  }
}

///|
/// Whether `hash_seed` drew entropy from the host environment. Always `false`,
/// keeping container hashes deterministic and Sans-I/O across all targets.
///
/// ```mbt check
/// test {
///   let _ = @spec.hash_seed()
///   @test.assert_eq(@spec.hash_seed_is_random(), false)
/// }
/// ```
pub fn hash_seed_is_random() -> Bool {
  false
}

///|
/// A seed derived from bytes the caller already holds, which is how a service
/// reproduces the layout of its tables across restarts: pass the same bytes and
/// every container lays out the same way.
///
/// ```mbt check
/// test {
///   @test.assert_eq(
///     @spec.hash_seed_from(b"moonstl"),
///     @spec.hash_seed_from(b"moonstl"),
///   )
///   @test.assert_not_eq(
///     @spec.hash_seed_from(b"moonstl"),
///     @spec.hash_seed_from(b"moonst"),
///   )
/// }
/// ```
pub fn hash_seed_from(bytes : BytesView) -> Int32 {
  // FNV-1a over the bytes, then the splitmix64 finalizer so that two similar
  // inputs land far apart, as a seed has to.
  let mut hash : UInt64 = 0xcbf29ce484222325
  for i in 0..<bytes.length() {
    hash = (hash ^ bytes[i].to_int().to_uint64()) * 0x100000001b3
  }
  let mixed = mix64(hash)
  let seed = (mixed >> 32).to_uint().reinterpret_as_int()
  if seed == 0 {
    1
  } else {
    seed
  }
}

///|
/// The finalizer splitmix64 uses, which spreads any input across all 64 bits.
fn mix64(value : UInt64) -> UInt64 {
  let mut z = value
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9
  z = (z ^ (z >> 27)) * 0x94d049bb133111eb
  z ^ (z >> 31)
}

///|
priv struct SeedState {
  mut value : Int32?
}

///|
let seed_state : SeedState = { value: None, }
