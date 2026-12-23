// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "container index laws" {
  assert_true(@laws.law_ring_index_bounds(0, 8))
  assert_true(@laws.law_ring_index_bounds(7, 8))
  assert_true(@laws.law_midpoint_in_range(10, 20))
}
