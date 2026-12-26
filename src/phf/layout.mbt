///|
/// The trade `PhfBuilder` makes between build time, table size and stored index.
///
/// `Search` is the `phf` crate's default: a displacement table over a table of
/// about `10/9` slots per key, found by searching each bucket's displacement.
/// `Quick` follows `quickphf`: the table holds about two slots per key, so almost
/// every bucket is placed at displacement zero and the search disappears.
/// `Minimal` follows `entropy-map`: the entries are kept dense and the slot is
/// turned into an entry index by a rank structure over the occupied slots.
#derive(Eq, Debug)
pub(all) enum PhfBuild {
  Search
  Quick
  Minimal
}

///|
pub extend PhfBuild with Eq::{equal, not_equal}

///|
pub extend PhfBuild with Debug::{to_repr}

///|
pub impl Show for PhfBuild with fn output(self, logger) {
  logger.write_string(
    match self {
      Search => "Search"
      Quick => "Quick"
      Minimal => "Minimal"
    },
  )
}

///|
pub extend PhfBuild with Show::{to_string, output}

///|
/// How a table is laid out. `seed` is fixed rather than drawn from the process
/// entropy on purpose: the generated source is checked in and compared byte for
/// byte, so the search has to start from the same place on every machine.
#derive(Eq, Debug)
pub(all) struct PhfOptions {
  build : PhfBuild
  seed : Int32
}

///|
pub extend PhfOptions with Eq::{equal, not_equal}

///|
pub extend PhfOptions with Debug::{to_repr}

///|
/// The preset: the `phf` crate's displacement search, starting from seed zero.
pub let phf_options : PhfOptions = { build: Search, seed: 0, }

///|
pub impl @moonknob.Mergeable for PhfOptions with fn merge_into(
  self,
  extra,
  merge,
  prefix,
) {
  let k_build = @moonknob.Merge::scoped_name(prefix, "build")
  let k_seed = @moonknob.Merge::scoped_name(prefix, "seed")
  {
    build: merge.pick(k_build, self.build, Some(extra.build)),
    seed: merge.pick(k_seed, self.seed, Some(extra.seed)),
  }
}

///|
/// Resolves `PhfOptions` via `@moonknob.Merge` across `Preset < Config < Flat`.
pub fn PhfOptions::resolve(
  config? : PhfOptions,
  build? : PhfBuild,
  seed? : Int32,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
) -> PhfOptions {
  let base = match config {
    Some(cfg) => @spec.merge_options(phf_options, cfg, wins~)
    None => phf_options
  }
  let m = @moonknob.Merge::new(wins)
  {
    build: m.pick("build", base.build, build),
    seed: m.pick("seed", base.seed, seed),
  }
}

///|
/// A perfect hash layout: everything a lookup needs that does not depend on the
/// key or the value type.
///
/// A key in bucket `b` with hash `h` sits in slot
/// `((h & 0xFFFFFFFF) + disps[b]) % table_len`. With `build` set to `Minimal`
/// that slot is an intermediate value only: the map keeps a rank structure over
/// the occupied slots and stores the entries densely.
///
/// The fields are public because a generated module embeds one of these as a
/// plain struct literal instead of running the builder at start-up. Nothing
/// trusts such a literal: `PhfMap::from_layout` re-derives the slots from the
/// keys it is given and refuses a layout that does not fit them.
#derive(Eq, Debug)
pub(all) struct PhfLayout {
  build : PhfBuild
  salt : UInt64
  buckets : Int32
  table_len : Int32
  length : Int32
  disps : Array[Int32]
}

///|
pub extend PhfLayout with Eq::{equal, not_equal}

///|
pub extend PhfLayout with Debug::{to_repr}

///|
/// How a slot becomes an entry index. `Direct` is a slot-to-index array with `-1`
/// for a free slot; `Ranked` is the `Minimal` representation.
pub enum PhfIndex {
  Direct(FixedArray[Int32])
  Ranked(PhfRank)
}

///|
/// The `Minimal` index: a bitmap of the occupied slots, the number of set bits
/// before each word, and one `Int32` per entry in slot order. Reading an index
/// costs a shift, a mask and a popcount instead of a table lookup, and the stored
/// data is one word per 64 slots plus one index per key.
pub struct PhfRank {
  words : FixedArray[UInt64]
  prefixes : FixedArray[Int32]
  dense : FixedArray[Int32]
}

///|
fn PhfRank::lookup(self : PhfRank, slot : Int32) -> Int32? {
  let word = slot / 64
  let offset = slot % 64
  let bit : UInt64 = 1
  if ((self.words[word] >> offset) & bit) == bit {
    let lower = (self.words[word] & ((bit << offset) - bit)).popcnt()
    Some(self.dense[self.prefixes[word] + lower])
  } else {
    None
  }
}

///|
fn PhfIndex::lookup(self : PhfIndex, slot : Int32) -> Int32? {
  match self {
    Direct(slots) => {
      let index = slots[slot]
      if index < 0 {
        None
      } else {
        Some(index)
      }
    }
    Ranked(rank) => rank.lookup(slot)
  }
}

///|
/// Turns a slot owner array into the index a map reads.
fn make_index(owner : FixedArray[Int32], layout : PhfLayout) -> PhfIndex {
  match layout.build {
    Minimal => Ranked(rank_from_owner(owner, layout.table_len, layout.length))
    _ => Direct(owner)
  }
}

///|
/// Builds the `Minimal` rank structure: the occupancy bitmap, the prefix popcount
/// of every word, and the entry indices in slot order.
fn rank_from_owner(
  owner : FixedArray[Int32],
  table_len : Int32,
  length : Int32,
) -> PhfRank {
  let word_count = (table_len + 63) / 64
  let words : FixedArray[UInt64] = FixedArray::make(word_count, 0)
  for slot in 0..<table_len {
    if owner[slot] >= 0 {
      let bit : UInt64 = 1
      words[slot / 64] = words[slot / 64] | (bit << (slot % 64))
    }
  }
  let prefixes : FixedArray[Int32] = FixedArray::make(word_count, 0)
  let mut running = 0
  for word in 0..<word_count {
    prefixes[word] = running
    running = running + words[word].popcnt()
  }
  let dense : FixedArray[Int32] = FixedArray::make(length, 0)
  let mut rank = 0
  for slot in 0..<table_len {
    if owner[slot] >= 0 {
      dense[rank] = owner[slot]
      rank = rank + 1
    }
  }
  { words, prefixes, dense, }
}

///|
/// A copy of a layout whose displacement array the map owns, so that mutating
/// the literal a caller still holds cannot corrupt lookups.
fn copy_layout(layout : PhfLayout) -> PhfLayout {
  {
    build: layout.build,
    salt: layout.salt,
    buckets: layout.buckets,
    table_len: layout.table_len,
    length: layout.length,
    disps: layout.disps.copy(),
  }
}
