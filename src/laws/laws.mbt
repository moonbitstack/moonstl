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
  let mid = lo + ((hi - lo) >> 1)
  mid >= lo && mid <= hi
}
