// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "container index and invariant laws" {
  assert_true(@laws.law_ring_index_bounds(0, 8))
  assert_true(@laws.law_ring_index_bounds(7, 8))
  assert_true(@laws.law_midpoint_in_range(10, 20))
  assert_true(@laws.law_ring_bijection(5, 1, 6, 8))
  assert_true(@laws.law_ring_wrap_inverse(5, 6, 8))
  assert_true(@laws.law_slotkey_non_aliasing(3, 1, 3, 2))
  assert_true(@laws.law_dsu_size_conservation(4, 7, 10, 5))
  assert_true(@laws.law_fenwick_lowbit_partition(12, 4))
  assert_true(@laws.law_rsdict_rank_complement(100, 37))
  assert_true(@laws.law_rsdict_rank_select_galois(12, 12, 5))
  assert_true(@laws.law_elias_fano_roundtrip(12345, 64))
  assert_true(@laws.law_lens_get_put(7, 9))
  assert_true(@laws.law_lens_put_get(7, 9, 42))
  assert_true(@laws.law_lens_put_put(7, 9, 11, 42))
  assert_true(@laws.law_segtree_child_bounds(5, 16))
  assert_true(@laws.law_bitvec_word_bijection(513))
  assert_true(@laws.law_imvec_radix_bounds(777))
}
