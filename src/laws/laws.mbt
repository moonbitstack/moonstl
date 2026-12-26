// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Advancing a ring buffer index modulo capacity stays within `[0, cap)`.
pub fn law_ring_index_bounds(
  idx : Int32,
  cap : Int32,
) -> Bool where {
  proof_require: cap > 0 && cap < 1000000 && idx >= 0 && idx < cap,
  proof_ensure: res => res == true,
} {
  let next = (idx + 1) % cap
  next >= 0 && next < cap
}

///|
/// Overflow-safe binary-search midpoint stays inside `[lo, hi]`.
pub fn law_midpoint_in_range(
  lo : Int32,
  hi : Int32,
) -> Bool where {
  proof_require: lo >= 0 && hi >= lo && hi < 1000000,
  proof_ensure: res => res == true,
} {
  let mid = lo + (hi - lo) / 2
  mid >= lo && mid <= hi
}

///|
/// RingBuffer modular mapping `(head + off) % cap` is injective across
/// distinct logical offsets `0 <= a < b < cap`.
pub fn law_ring_bijection(
  head : Int32,
  a : Int32,
  b : Int32,
  cap : Int32,
) -> Bool where {
  proof_require: cap > 1 &&
  cap < 1000000 &&
  head >= 0 &&
  head < cap &&
  a >= 0 &&
  b > a &&
  b < cap,
  proof_ensure: res => res == true,
} {
  let pa = (head + a) % cap
  let pb = (head + b) % cap
  pa != pb && pa >= 0 && pa < cap && pb >= 0 && pb < cap
}

///|
/// RingBuffer physical-to-logical offset mapping is the exact left inverse of
/// `(head + off) % cap`.
pub fn law_ring_wrap_inverse(
  head : Int32,
  off : Int32,
  cap : Int32,
) -> Bool where {
  proof_require: cap > 0 &&
  cap < 1000000 &&
  head >= 0 &&
  head < cap &&
  off >= 0 &&
  off < cap,
  proof_ensure: res => res == true,
} {
  let phys = (head + off) % cap
  let back = (phys - head + cap) % cap
  back == off
}

///|
/// SlotKey generation bump on slot reuse guarantees stale keys never alias
/// live keys (`(slot, gen) != (slot, gen + 1)`), and distinct slots never alias.
pub fn law_slotkey_non_aliasing(
  slot_a : Int32,
  gen_a : Int32,
  slot_b : Int32,
  gen_b : Int32,
) -> Bool where {
  proof_require: slot_a >= 0 &&
  slot_b >= 0 &&
  gen_a >= 0 &&
  gen_a < 1000000 &&
  gen_b >= 0 &&
  gen_b < 1000000 &&
  (slot_a != slot_b || gen_b == gen_a + 1),
  proof_ensure: res => res == true,
} {
  slot_a != slot_b || gen_a != gen_b
}

///|
/// DisjointSet union of two distinct components conserves total element count
/// and reduces component count by exactly one while remaining positive.
pub fn law_dsu_size_conservation(
  size_a : Int32,
  size_b : Int32,
  rest : Int32,
  comps : Int32,
) -> Bool where {
  proof_require: size_a >= 1 &&
  size_a < 100000 &&
  size_b >= 1 &&
  size_b < 100000 &&
  rest >= 0 &&
  rest < 100000 &&
  comps >= 2 &&
  comps <= size_a + size_b + rest,
  proof_ensure: res => res == true,
} {
  let merged = size_a + size_b
  let total_before = size_a + size_b + rest
  let total_after = merged + rest
  let comps_after = comps - 1
  total_before == total_after &&
  merged > size_a &&
  merged > size_b &&
  comps_after >= 1
}

///|
/// Fenwick tree lowbit partition: peeling a block of size `lb` (`1 <= lb <= idx`)
/// splits `[1, idx]` into disjoint `[1, idx - lb]` and `[idx - lb + 1, idx]`
/// with exact length conservation.
pub fn law_fenwick_lowbit_partition(
  idx : Int32,
  lb : Int32,
) -> Bool where {
  proof_require: idx >= 1 && idx < 1000000 && lb >= 1 && lb <= idx,
  proof_ensure: res => res == true,
} {
  let prev = idx - lb
  let block_start = prev + 1
  let block_len = idx - block_start + 1
  prev >= 0 && prev < block_start && block_len == lb && prev + block_len == idx
}

///|
/// RsBitVec rank complementarity: `rank0(pos) = pos - rank1(pos)` satisfies
/// `rank0(pos) + rank1(pos) == pos` and stays within `[0, pos]`.
pub fn law_rsdict_rank_complement(
  pos : Int32,
  ones : Int32,
) -> Bool where {
  proof_require: pos >= 0 && pos < 1000000 && ones >= 0 && ones <= pos,
  proof_ensure: res => res == true,
} {
  let zeros = pos - ones
  zeros >= 0 && zeros <= pos && zeros + ones == pos
}

///|
/// RsBitVec Galois connection between `rank1` and `select1`: at the exact
/// `k`-th one-bit `sel`, `rank1(sel) == k` and `rank1(sel + 1) == k + 1`, so
/// monotone `rank1(p)` separates positions `<= sel` from positions `>= sel + 1`.
pub fn law_rsdict_rank_select_galois(
  rank_at_sel : Int32,
  k : Int32,
  extra_ones : Int32,
) -> Bool where {
  proof_require: k >= 0 &&
  k < 1000000 &&
  rank_at_sel == k &&
  extra_ones >= 0 &&
  extra_ones < 1000000,
  proof_ensure: res => res == true,
} {
  let rank_after_sel = rank_at_sel + 1
  let rank_later = rank_after_sel + extra_ones
  rank_at_sel <= k && rank_after_sel > k && rank_later >= k + 1
}

///|
/// Elias-Fano upper/lower split by radix `base` is an exact lossless round-trip.
pub fn law_elias_fano_roundtrip(
  item : Int32,
  base : Int32,
) -> Bool where {
  proof_require: item >= 0 && item < 1000000 && base >= 1 && base <= 65536,
  proof_ensure: res => res == true,
} {
  let high = item / base
  let low = item % base
  low >= 0 && low < base && high * base + low == item
}

///|
/// Optic Lens Get-Put law: writing back the focused component read from `(a, b)`
/// yields the exact original pair `(a, b)`.
pub fn law_lens_get_put(
  a : Int32,
  b : Int32,
) -> Bool where {
  proof_require: a >= -100000 && a <= 100000 && b >= -100000 && b <= 100000,
  proof_ensure: res => res == true,
} {
  let got = a
  let rebuilt_a = got
  let rebuilt_b = b
  rebuilt_a == a && rebuilt_b == b
}

///|
/// Optic Lens Put-Get law: reading the focused component after writing `x`
/// into `(a, b)` returns `x` while leaving `b` untouched.
pub fn law_lens_put_get(
  a : Int32,
  b : Int32,
  x : Int32,
) -> Bool where {
  proof_require: a >= -100000 &&
  a <= 100000 &&
  b >= -100000 &&
  b <= 100000 &&
  x >= -100000 &&
  x <= 100000,
  proof_ensure: res => res == true,
} {
  let updated_a = x
  let updated_b = b
  let got = updated_a
  got == x && updated_b == b
}

///|
/// Optic Lens Put-Put law: writing `x1` then `x2` into `(a, b)` produces the
/// exact same state as writing `x2` directly.
pub fn law_lens_put_put(
  a : Int32,
  b : Int32,
  x1 : Int32,
  x2 : Int32,
) -> Bool where {
  proof_require: a >= -100000 &&
  a <= 100000 &&
  b >= -100000 &&
  b <= 100000 &&
  x1 >= -100000 &&
  x1 <= 100000 &&
  x2 >= -100000 &&
  x2 <= 100000,
  proof_ensure: res => res == true,
} {
  let after_two_a = x2
  let after_two_b = b
  let after_one_a = x2
  let after_one_b = b
  after_two_a == after_one_a && after_two_b == after_one_b
}

///|
/// Iterative SegmentTree parent-child bijection: internal node `p` in
/// `[1, size - 1]` has distinct children `2*p` and `2*p + 1` in `[2, 2*size - 1]`
/// whose parent division recovers `p`.
pub fn law_segtree_child_bounds(
  p : Int32,
  size : Int32,
) -> Bool where {
  proof_require: size >= 2 && size < 500000 && p >= 1 && p < size,
  proof_ensure: res => res == true,
} {
  let left = 2 * p
  let right = 2 * p + 1
  left >= 2 &&
  right < 2 * size &&
  left < right &&
  left / 2 == p &&
  right / 2 == p
}

///|
/// BitVec 64-bit word/bit decomposition `(idx / 64, idx % 64)` is a bijection.
pub fn law_bitvec_word_bijection(
  idx : Int32,
) -> Bool where {
  proof_require: idx >= 0 && idx < 1000000,
  proof_ensure: res => res == true,
} {
  let word = idx / 64
  let bit = idx % 64
  word >= 0 && bit >= 0 && bit < 64 && word * 64 + bit == idx
}

///|
/// ImVec / HAMT 32-way radix decomposition `(idx / 32, idx % 32)` stays strictly
/// inside `[0, 32)` per level and reconstructs `idx`.
pub fn law_imvec_radix_bounds(
  idx : Int32,
) -> Bool where {
  proof_require: idx >= 0 && idx < 1024,
  proof_ensure: res => res == true,
} {
  let branch = idx / 32
  let leaf = idx % 32
  branch >= 0 &&
  branch < 32 &&
  leaf >= 0 &&
  leaf < 32 &&
  branch * 32 + leaf == idx
}
