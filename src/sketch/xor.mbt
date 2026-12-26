///| Static O(n)-peeling Xor8 and Xor16 membership filters (Graf & Lemire 2020).

///|
fn xor_reduce(hash : UInt32, n : Int32) -> Int32 {
  ((hash.to_uint64() * n.to_uint64()) >> 32).to_int()
}

///|
fn xor_slots(h : UInt64, block_len : Int32) -> (Int32, Int32, Int32) {
  let r0 = h.to_uint()
  let r1 = ((h >> 21) | (h << 43)).to_uint()
  let r2 = ((h >> 42) | (h << 22)).to_uint()
  let h0 = xor_reduce(r0, block_len)
  let h1 = block_len + xor_reduce(r1, block_len)
  let h2 = 2 * block_len + xor_reduce(r2, block_len)
  (h0, h1, h2)
}

///|
fn xor_fp(h : UInt64) -> UInt32 {
  (h ^ (h >> 32)).to_uint()
}

///|
fn[T : Hash] unique_hashes(items : ArrayView[T], seed : Int32) -> Array[UInt64] {
  let seen : Map[UInt64, Unit] = Map([])
  let out : Array[UInt64] = []
  for item in items {
    let h = hash_with_seed(item, seed)
    if !seen.contains(h) {
      seen.set(h, ())
      out.push(h)
    }
  }
  out
}

///|
fn xor_peel(
  raw : Array[UInt64],
  block_len : Int32,
  salt : UInt64,
) -> (Array[UInt64], Array[Int32])? {
  let total = 3 * block_len
  let xor_mask : Array[UInt64] = Array::make(total, 0UL)
  let counts : Array[Int32] = Array::make(total, 0)
  for r in raw {
    let h = mix64(r ^ salt)
    let (h0, h1, h2) = xor_slots(h, block_len)
    xor_mask[h0] = xor_mask[h0] ^ h
    counts[h0] = counts[h0] + 1
    xor_mask[h1] = xor_mask[h1] ^ h
    counts[h1] = counts[h1] + 1
    xor_mask[h2] = xor_mask[h2] ^ h
    counts[h2] = counts[h2] + 1
  }
  let alone : Array[Int32] = []
  for i in 0..<total {
    if counts[i] == 1 {
      alone.push(i)
    }
  }
  let stack_h : Array[UInt64] = []
  let stack_s : Array[Int32] = []
  let mut head = 0
  while head < alone.length() {
    let slot = alone[head]
    head = head + 1
    if counts[slot] != 1 {
      continue
    }
    let h = xor_mask[slot]
    stack_h.push(h)
    stack_s.push(slot)
    let (h0, h1, h2) = xor_slots(h, block_len)
    xor_mask[h0] = xor_mask[h0] ^ h
    counts[h0] = counts[h0] - 1
    if counts[h0] == 1 {
      alone.push(h0)
    }
    xor_mask[h1] = xor_mask[h1] ^ h
    counts[h1] = counts[h1] - 1
    if counts[h1] == 1 {
      alone.push(h1)
    }
    xor_mask[h2] = xor_mask[h2] ^ h
    counts[h2] = counts[h2] - 1
    if counts[h2] == 1 {
      alone.push(h2)
    }
  }
  if stack_h.length() == raw.length() {
    Some((stack_h, stack_s))
  } else {
    None
  }
}

///|
/// Immutable 8-bit Xor filter (~1.23 bytes/key, 0% false negatives, ~0.39% FPR)
/// built in linear O(n) time via hypergraph peeling.
#warnings("-unused_type_variable")
struct Xor8[T] {
  seed : Int32
  salt : UInt64
  count : Int32
  block_len : Int32
  fingerprints : Array[Byte]
}

///|
/// Builds an immutable `Xor8` filter covering all keys in `items`.
pub fn[T : Hash] Xor8::from_array(
  items : ArrayView[T],
  seed~ : Int32 = 0,
) -> Xor8[T] raise @spec.Refused {
  let raw = unique_hashes(items, seed)
  let n = raw.length()
  if n == 0 {
    return { seed, salt: 0UL, count: 0, block_len: 0, fingerprints: [], }
  }
  let cap = (1.23 * n.to_double()).to_int() + 32
  let block_len = (cap + 2) / 3
  let total = 3 * block_len
  for attempt in 0..<128 {
    let salt = mix64(attempt.to_uint64() ^ 0x9E3779B97F4A7C15UL)
    match xor_peel(raw, block_len, salt) {
      Some((stack_h, stack_s)) => {
        let fps : Array[Byte] = Array::make(total, b'\x00')
        let mut idx = stack_h.length() - 1
        while idx >= 0 {
          let h = stack_h[idx]
          let slot = stack_s[idx]
          let (h0, h1, h2) = xor_slots(h, block_len)
          let target = (xor_fp(h) & 0xFFU).reinterpret_as_int()
          let v = target ^
            fps[h0].to_int() ^
            fps[h1].to_int() ^
            fps[h2].to_int()
          fps[slot] = (v & 0xFF).to_byte()
          idx = idx - 1
        }
        return { seed, salt, count: n, block_len, fingerprints: fps, }
      }
      None => ()
    }
  }
  raise @spec.Refused::Capacity(got=n)
}

///|
/// Tests whether `item` may belong to the filter (zero false negatives).
pub fn[T : Hash] Xor8::contains(self : Xor8[T], item : T) -> Bool {
  if self.block_len == 0 {
    return false
  }
  let h = mix64(hash_with_seed(item, self.seed) ^ self.salt)
  let (h0, h1, h2) = xor_slots(h, self.block_len)
  let got = self.fingerprints[h0].to_int() ^
    self.fingerprints[h1].to_int() ^
    self.fingerprints[h2].to_int()
  got == (xor_fp(h) & 0xFFU).reinterpret_as_int()
}

///|
/// Number of distinct keys encoded in the filter.
pub fn[T] Xor8::length(self : Xor8[T]) -> Int32 {
  self.count
}

///|
/// Whether the filter encodes zero keys.
pub fn[T] Xor8::is_empty(self : Xor8[T]) -> Bool {
  self.count == 0
}

///|
/// Number of fingerprint slots (`3 * block_len`).
pub fn[T] Xor8::capacity(self : Xor8[T]) -> Int32 {
  self.fingerprints.length()
}

///|
/// Storage footprint of the fingerprint array in bytes.
pub fn[T] Xor8::byte_size(self : Xor8[T]) -> Int32 {
  self.fingerprints.length()
}

///|
/// Average fingerprint bits stored per unique key.
pub fn[T] Xor8::bits_per_key(self : Xor8[T]) -> Double {
  if self.count == 0 {
    0.0
  } else {
    8.0 * self.byte_size().to_double() / self.count.to_double()
  }
}

///|
/// Encodes the filter into a self-describing byte buffer.
pub fn[T] Xor8::encode(self : Xor8[T]) -> Bytes {
  let w = Writer::new()
  w.write_header(MAGIC_XOR8)
  w.write_u32(self.seed.reinterpret_as_uint())
  w.write_u64(self.salt)
  w.write_u32(self.count.reinterpret_as_uint())
  w.write_u32(self.block_len.reinterpret_as_uint())
  for b in self.fingerprints {
    w.write_byte(b.to_int())
  }
  w.to_bytes()
}

///|
/// Decodes an `Xor8` filter previously written by [`Xor8::encode`].
pub fn[T] Xor8::decode(bytes : BytesView) -> Xor8[T] raise @spec.Refused {
  let r = Reader::new(bytes)
  r.read_header(MAGIC_XOR8)
  let seed = r.read_u32().reinterpret_as_int()
  let salt = r.read_u64()
  let count = r.read_u32().reinterpret_as_int()
  let block_len = r.read_u32().reinterpret_as_int()
  if count < 0 || block_len < 0 || block_len > r.remaining() / 3 {
    decode_failure()
  }
  let total = 3 * block_len
  let fps : Array[Byte] = []
  for _ in 0..<total {
    fps.push(r.read_byte().to_byte())
  }
  r.expect_end()
  { seed, salt, count, block_len, fingerprints: fps, }
}

///|
/// Immutable 16-bit Xor filter (~2.46 bytes/key, 0% false negatives, ~0.0015% FPR).
#warnings("-unused_type_variable")
struct Xor16[T] {
  seed : Int32
  salt : UInt64
  count : Int32
  block_len : Int32
  fingerprints : Array[Byte]
}

///|
fn read_u16_le(buf : Array[Byte], slot : Int32) -> Int32 {
  let idx = slot * 2
  buf[idx].to_int() | (buf[idx + 1].to_int() << 8)
}

///|
fn write_u16_le(buf : Array[Byte], slot : Int32, val16 : Int32) -> Unit {
  let idx = slot * 2
  buf[idx] = (val16 & 0xFF).to_byte()
  buf[idx + 1] = ((val16 >> 8) & 0xFF).to_byte()
}

///|
/// Builds an immutable `Xor16` filter covering all keys in `items`.
pub fn[T : Hash] Xor16::from_array(
  items : ArrayView[T],
  seed~ : Int32 = 0,
) -> Xor16[T] raise @spec.Refused {
  let raw = unique_hashes(items, seed)
  let n = raw.length()
  if n == 0 {
    return { seed, salt: 0UL, count: 0, block_len: 0, fingerprints: [], }
  }
  let cap = (1.23 * n.to_double()).to_int() + 32
  let block_len = (cap + 2) / 3
  let total = 3 * block_len
  for attempt in 0..<128 {
    let salt = mix64(attempt.to_uint64() ^ 0x9E3779B97F4A7C15UL)
    match xor_peel(raw, block_len, salt) {
      Some((stack_h, stack_s)) => {
        let fps : Array[Byte] = Array::make(total * 2, b'\x00')
        let mut idx = stack_h.length() - 1
        while idx >= 0 {
          let h = stack_h[idx]
          let slot = stack_s[idx]
          let (h0, h1, h2) = xor_slots(h, block_len)
          let target = (xor_fp(h) & 0xFFFFU).reinterpret_as_int()
          let v = target ^
            read_u16_le(fps, h0) ^
            read_u16_le(fps, h1) ^
            read_u16_le(fps, h2)
          write_u16_le(fps, slot, v)
          idx = idx - 1
        }
        return { seed, salt, count: n, block_len, fingerprints: fps, }
      }
      None => ()
    }
  }
  raise @spec.Refused::Capacity(got=n)
}

///|
/// Tests whether `item` may belong to the filter (zero false negatives).
pub fn[T : Hash] Xor16::contains(self : Xor16[T], item : T) -> Bool {
  if self.block_len == 0 {
    return false
  }
  let h = mix64(hash_with_seed(item, self.seed) ^ self.salt)
  let (h0, h1, h2) = xor_slots(h, self.block_len)
  let got = read_u16_le(self.fingerprints, h0) ^
    read_u16_le(self.fingerprints, h1) ^
    read_u16_le(self.fingerprints, h2)
  got == (xor_fp(h) & 0xFFFFU).reinterpret_as_int()
}

///|
/// Number of distinct keys encoded in the filter.
pub fn[T] Xor16::length(self : Xor16[T]) -> Int32 {
  self.count
}

///|
/// Whether the filter encodes zero keys.
pub fn[T] Xor16::is_empty(self : Xor16[T]) -> Bool {
  self.count == 0
}

///|
/// Number of fingerprint slots (`3 * block_len`).
pub fn[T] Xor16::capacity(self : Xor16[T]) -> Int32 {
  self.fingerprints.length() / 2
}

///|
/// Storage footprint of the fingerprint array in bytes.
pub fn[T] Xor16::byte_size(self : Xor16[T]) -> Int32 {
  self.fingerprints.length()
}

///|
/// Average fingerprint bits stored per unique key.
pub fn[T] Xor16::bits_per_key(self : Xor16[T]) -> Double {
  if self.count == 0 {
    0.0
  } else {
    8.0 * self.byte_size().to_double() / self.count.to_double()
  }
}

///|
/// Encodes the filter into a self-describing byte buffer.
pub fn[T] Xor16::encode(self : Xor16[T]) -> Bytes {
  let w = Writer::new()
  w.write_header(MAGIC_XOR16)
  w.write_u32(self.seed.reinterpret_as_uint())
  w.write_u64(self.salt)
  w.write_u32(self.count.reinterpret_as_uint())
  w.write_u32(self.block_len.reinterpret_as_uint())
  for b in self.fingerprints {
    w.write_byte(b.to_int())
  }
  w.to_bytes()
}

///|
/// Decodes an `Xor16` filter previously written by [`Xor16::encode`].
pub fn[T] Xor16::decode(bytes : BytesView) -> Xor16[T] raise @spec.Refused {
  let r = Reader::new(bytes)
  r.read_header(MAGIC_XOR16)
  let seed = r.read_u32().reinterpret_as_int()
  let salt = r.read_u64()
  let count = r.read_u32().reinterpret_as_int()
  let block_len = r.read_u32().reinterpret_as_int()
  if count < 0 || block_len < 0 || block_len > r.remaining() / 6 {
    decode_failure()
  }
  let total_bytes = 6 * block_len
  let fps : Array[Byte] = []
  for _ in 0..<total_bytes {
    fps.push(r.read_byte().to_byte())
  }
  r.expect_end()
  { seed, salt, count, block_len, fingerprints: fps, }
}
