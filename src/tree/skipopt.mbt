///|
/// The shape of a skip list: how often a node is promoted to the next level, the
/// highest level it may reach, and the seed its coin flips come from. The
/// probability of 0.25 is what Redis uses, which keeps the level count low while
/// keeping the paths short.
#derive(Eq, Debug)
pub(all) struct SkipListOptions {
  probability : Double
  max_level : Int32
  seed : Int32
}

///|
pub extend SkipListOptions with Eq::{equal, not_equal}

///|
pub extend SkipListOptions with Debug::{to_repr}

///|
/// The preset: a quarter of the nodes climb to the next level, and thirty-two
/// levels cover 4^32 entries.
pub let skip_list_options : SkipListOptions = {
  probability: 0.25,
  max_level: 32,
  seed: @spec.hash_seed(),
}

///|
pub impl @moonknob.Mergeable for SkipListOptions with fn merge_into(
  self,
  extra,
  merge,
  prefix,
) {
  let k_prob = @moonknob.Merge::scoped_name(prefix, "probability")
  let k_max = @moonknob.Merge::scoped_name(prefix, "max_level")
  let k_seed = @moonknob.Merge::scoped_name(prefix, "seed")
  {
    probability: merge.pick(k_prob, self.probability, Some(extra.probability)),
    max_level: merge.pick(k_max, self.max_level, Some(extra.max_level)),
    seed: merge.pick(k_seed, self.seed, Some(extra.seed)),
  }
}

///|
/// Resolves `SkipListOptions` through `@moonknob.Merge` across `Preset < Config < Flat`.
pub fn SkipListOptions::resolve(
  config? : SkipListOptions,
  probability? : Double,
  max_level? : Int32,
  seed? : Int32,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
) -> SkipListOptions {
  let base = match config {
    Some(cfg) => @spec.merge_options(skip_list_options, cfg, wins~)
    None => skip_list_options
  }
  let m = @moonknob.Merge::new(wins)
  {
    probability: m.pick("probability", base.probability, probability),
    max_level: m.pick("max_level", base.max_level, max_level),
    seed: m.pick("seed", base.seed, seed),
  }
}
