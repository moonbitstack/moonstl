///| Static 3-wise Binary Fuse filters (Graf & Lemire 2022): ~1.125 bytes/key for
/// `BinaryFuse8` (~9 bits/key) and ~2.25 bytes/key for `BinaryFuse16`, zero false
/// negatives, linear O(n) peeling construction.

///|
fn fuse_mulhi64(a : UInt64, b : UInt64) -> UInt64 {
  let a_lo = a & 0xFFFFFFFFUL
  let a_hi = a >> 32
  let b_lo = b & 0xFFFFFFFFUL
  let b_hi = b >> 32
  let p0 = a_lo * b_lo
  let p1 = a_lo * b_hi
  let p2 = a_hi * b_lo
  let p3 = a_hi * b_hi
  let carry = ((p0 >> 32) + (p1 & 0xFFFFFFFFUL) + (p2 & 0xFFFFFFFFUL)) >> 32
  p3 + (p1 >> 32) + (p2 >> 32) + carry
}

///|
fn fuse_segment_length(size : Int32) -> Int32 {
  if size <= 1 {
    return 4
  }
  let exp = (@math.ln(size.to_double()) / @math.ln(3.33) + 2.25).to_int()
  let clamped = if exp < 2 { 2 } else if exp > 18 { 18 } else { exp }
  1 << clamped
}

///|
fn fuse_size_factor(size : Int32) -> Double {
  let s = if size < 2 { 2.0 } else { size.to_double() }
  let ratio = @math.ln(1000000.0) / @math.ln(s)
  let r = if ratio < 1.0 { 1.0 } else { ratio }
  let f = 0.875 + 0.25 * r
  if f < 1.125 {
    1.125
  } else {
    f
  }
}

///|
fn fuse_layout(size : Int32) -> (Int32, Int32, Int32) {
  let seg_len = fuse_segment_length(size)
  let cap = (size.to_double() * fuse_size_factor(size)).to_int()
  let init_seg = (cap + seg_len - 1) / seg_len - 2
  let seg_count = if init_seg < 1 { 1 } else { init_seg }
  let array_len = (seg_count + 2) * seg_len
  (seg_len, seg_count, array_len)
}

///|
fn fuse_slots(
  h : UInt64,
  seg_len : Int32,
  seg_count_len : Int32,
) -> (Int32, Int32, Int32) {
  let mask = seg_len - 1
  let h0 = fuse_mulhi64(h, seg_count_len.to_uint64()).to_int()
  let mut h1 = h0 + seg_len
  let mut h2 = h1 + seg_len
  h1 = h1 ^ ((h >> 18).to_int() & mask)
  h2 = h2 ^ (h.to_int() & mask)
  (h0, h1, h2)
}

///|
fn fuse_peel(
  raw : Array[UInt64],
  seg_len : Int32,
  seg_count : Int32,
  salt : UInt64,
) -> (Array[UInt64], Array[Int32])? {
  let seg_count_len = seg_count * seg_len
  let total = (seg_count + 2) * seg_len
  let xor_mask : Array[UInt64] = Array::make(total, 0UL)
  let counts : Array[Int32] = Array::make(total, 0)
  for r in raw {
    let h = mix64(r ^ salt)
    let (h0, h1, h2) = fuse_slots(h, seg_len, seg_count_len)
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
    let (h0, h1, h2) = fuse_slots(h, seg_len, seg_count_len)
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
/// Immutable 8-bit 3-wise Binary Fuse filter (~1.125 bytes/key asymptotically,
/// 0% false negatives, ~0.39% FPR).
#warnings("-unused_type_variable")
struct BinaryFuse8[T] {
  seed : Int32
  salt : UInt64
  count : Int32
  seg_len : Int32
  seg_count : Int32
  fingerprints : Array[Byte]
}

///|
/// Builds an immutable `BinaryFuse8` filter covering all keys in `items`.
pub fn[T : Hash] BinaryFuse8::from_array(
  items : ArrayView[T],
  seed~ : Int32 = 0,
) -> BinaryFuse8[T] raise @spec.Refused {
  let raw = unique_hashes(items, seed)
  let n = raw.length()
  if n == 0 {
    return {
      seed,
      salt: 0UL,
      count: 0,
      seg_len: 0,
      seg_count: 0,
      fingerprints: [],
    }
  }
  let (seg_len, base_seg_count, _) = fuse_layout(n)
  for extra in 0..<4 {
    let seg_count = base_seg_count + extra
    let total = (seg_count + 2) * seg_len
    let seg_count_len = seg_count * seg_len
    for attempt in 0..<32 {
      let salt = mix64(
        (extra * 64 + attempt).to_uint64() ^ 0xD1B54A32D192ED03UL,
      )
      match fuse_peel(raw, seg_len, seg_count, salt) {
        Some((stack_h, stack_s)) => {
          let fps : Array[Byte] = Array::make(total, b'\x00')
          let mut idx = stack_h.length() - 1
          while idx >= 0 {
            let h = stack_h[idx]
            let slot = stack_s[idx]
            let (h0, h1, h2) = fuse_slots(h, seg_len, seg_count_len)
            let target = (xor_fp(h) & 0xFFU).reinterpret_as_int()
            let v = target ^
              fps[h0].to_int() ^
              fps[h1].to_int() ^
              fps[h2].to_int()
            fps[slot] = (v & 0xFF).to_byte()
            idx = idx - 1
          }
          return {
            seed,
            salt,
            count: n,
            seg_len,
            seg_count,
            fingerprints: fps,
          }
        }
        None => ()
      }
    }
  }
  raise @spec.Refused::Capacity(got=n)
}

///|
/// Tests whether `item` may belong to the filter (zero false negatives).
pub fn[T : Hash] BinaryFuse8::contains(self : BinaryFuse8[T], item : T) -> Bool {
  if self.seg_len == 0 {
    return false
  }
  let h = mix64(hash_with_seed(item, self.seed) ^ self.salt)
  let (h0, h1, h2) = fuse_slots(h, self.seg_len, self.seg_count * self.seg_len)
  let got = self.fingerprints[h0].to_int() ^
    self.fingerprints[h1].to_int() ^
    self.fingerprints[h2].to_int()
  got == (xor_fp(h) & 0xFFU).reinterpret_as_int()
}

///|
/// Number of distinct keys encoded in the filter.
pub fn[T] BinaryFuse8::length(self : BinaryFuse8[T]) -> Int32 {
  self.count
}

///|
/// Whether the filter encodes zero keys.
pub fn[T] BinaryFuse8::is_empty(self : BinaryFuse8[T]) -> Bool {
  self.count == 0
}

///|
/// Number of fingerprint slots `(seg_count + 2) * seg_len`.
pub fn[T] BinaryFuse8::capacity(self : BinaryFuse8[T]) -> Int32 {
  self.fingerprints.length()
}

///|
/// Storage footprint of the fingerprint array in bytes.
pub fn[T] BinaryFuse8::byte_size(self : BinaryFuse8[T]) -> Int32 {
  self.fingerprints.length()
}

///|
/// Average fingerprint bits stored per unique key.
pub fn[T] BinaryFuse8::bits_per_key(self : BinaryFuse8[T]) -> Double {
  if self.count == 0 {
    0.0
  } else {
    8.0 * self.byte_size().to_double() / self.count.to_double()
  }
}

///|
/// Encodes the filter into a self-describing byte buffer.
pub fn[T] BinaryFuse8::encode(self : BinaryFuse8[T]) -> Bytes {
  let w = Writer::new()
  w.write_header(MAGIC_FUSE8)
  w.write_u32(self.seed.reinterpret_as_uint())
  w.write_u64(self.salt)
  w.write_u32(self.count.reinterpret_as_uint())
  w.write_u32(self.seg_len.reinterpret_as_uint())
  w.write_u32(self.seg_count.reinterpret_as_uint())
  for b in self.fingerprints {
    w.write_byte(b.to_int())
  }
  w.to_bytes()
}

///|
/// Decodes a `BinaryFuse8` filter previously written by [`BinaryFuse8::encode`].
pub fn[T] BinaryFuse8::decode(
  bytes : BytesView,
) -> BinaryFuse8[T] raise @spec.Refused {
  let r = Reader::new(bytes)
  r.read_header(MAGIC_FUSE8)
  let seed = r.read_u32().reinterpret_as_int()
  let salt = r.read_u64()
  let count = r.read_u32().reinterpret_as_int()
  let seg_len = r.read_u32().reinterpret_as_int()
  let seg_count = r.read_u32().reinterpret_as_int()
  if count < 0 || seg_len < 0 || seg_count < 0 {
    decode_failure()
  }
  let total = if seg_len == 0 { 0 } else { (seg_count + 2) * seg_len }
  if total < 0 || total > r.remaining() {
    decode_failure()
  }
  let fps : Array[Byte] = []
  for _ in 0..<total {
    fps.push(r.read_byte().to_byte())
  }
  r.expect_end()
  { seed, salt, count, seg_len, seg_count, fingerprints: fps, }
}
