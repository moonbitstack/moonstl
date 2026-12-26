///| 16-bit 3-wise Binary Fuse filter (~2.25 bytes/key asymptotically, ~0.0015% FPR).

///|
/// Immutable 16-bit 3-wise Binary Fuse filter (~2.25 bytes/key asymptotically,
/// 0% false negatives, ~0.0015% FPR).
#warnings("-unused_type_variable")
struct BinaryFuse16[T] {
  seed : Int32
  salt : UInt64
  count : Int32
  seg_len : Int32
  seg_count : Int32
  fingerprints : Array[Byte]
}

///|
/// Builds an immutable `BinaryFuse16` filter covering all keys in `items`.
pub fn[T : Hash] BinaryFuse16::from_array(
  items : ArrayView[T],
  seed~ : Int32 = 0,
) -> BinaryFuse16[T] raise @spec.Refused {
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
          let fps : Array[Byte] = Array::make(total * 2, b'\x00')
          let mut idx = stack_h.length() - 1
          while idx >= 0 {
            let h = stack_h[idx]
            let slot = stack_s[idx]
            let (h0, h1, h2) = fuse_slots(h, seg_len, seg_count_len)
            let target = (xor_fp(h) & 0xFFFFU).reinterpret_as_int()
            let v = target ^
              read_u16_le(fps, h0) ^
              read_u16_le(fps, h1) ^
              read_u16_le(fps, h2)
            write_u16_le(fps, slot, v)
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
pub fn[T : Hash] BinaryFuse16::contains(
  self : BinaryFuse16[T],
  item : T,
) -> Bool {
  if self.seg_len == 0 {
    return false
  }
  let h = mix64(hash_with_seed(item, self.seed) ^ self.salt)
  let (h0, h1, h2) = fuse_slots(h, self.seg_len, self.seg_count * self.seg_len)
  let got = read_u16_le(self.fingerprints, h0) ^
    read_u16_le(self.fingerprints, h1) ^
    read_u16_le(self.fingerprints, h2)
  got == (xor_fp(h) & 0xFFFFU).reinterpret_as_int()
}

///|
/// Number of distinct keys encoded in the filter.
pub fn[T] BinaryFuse16::length(self : BinaryFuse16[T]) -> Int32 {
  self.count
}

///|
/// Whether the filter encodes zero keys.
pub fn[T] BinaryFuse16::is_empty(self : BinaryFuse16[T]) -> Bool {
  self.count == 0
}

///|
/// Number of fingerprint slots `(seg_count + 2) * seg_len`.
pub fn[T] BinaryFuse16::capacity(self : BinaryFuse16[T]) -> Int32 {
  self.fingerprints.length() / 2
}

///|
/// Storage footprint of the fingerprint array in bytes.
pub fn[T] BinaryFuse16::byte_size(self : BinaryFuse16[T]) -> Int32 {
  self.fingerprints.length()
}

///|
/// Average fingerprint bits stored per unique key.
pub fn[T] BinaryFuse16::bits_per_key(self : BinaryFuse16[T]) -> Double {
  if self.count == 0 {
    0.0
  } else {
    8.0 * self.byte_size().to_double() / self.count.to_double()
  }
}

///|
/// Encodes the filter into a self-describing byte buffer.
pub fn[T] BinaryFuse16::encode(self : BinaryFuse16[T]) -> Bytes {
  let w = Writer::new()
  w.write_header(MAGIC_FUSE16)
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
/// Decodes a `BinaryFuse16` filter previously written by [`BinaryFuse16::encode`].
pub fn[T] BinaryFuse16::decode(
  bytes : BytesView,
) -> BinaryFuse16[T] raise @spec.Refused {
  let r = Reader::new(bytes)
  r.read_header(MAGIC_FUSE16)
  let seed = r.read_u32().reinterpret_as_int()
  let salt = r.read_u64()
  let count = r.read_u32().reinterpret_as_int()
  let seg_len = r.read_u32().reinterpret_as_int()
  let seg_count = r.read_u32().reinterpret_as_int()
  if count < 0 || seg_len < 0 || seg_count < 0 {
    decode_failure()
  }
  let total_bytes = if seg_len == 0 { 0 } else { 2 * (seg_count + 2) * seg_len }
  if total_bytes < 0 || total_bytes > r.remaining() {
    decode_failure()
  }
  let fps : Array[Byte] = []
  for _ in 0..<total_bytes {
    fps.push(r.read_byte().to_byte())
  }
  r.expect_end()
  { seed, salt, count, seg_len, seg_count, fingerprints: fps, }
}
