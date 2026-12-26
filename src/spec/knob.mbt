///|
/// Shared configuration resolution built on `@moonknob.Merge`.
///
/// Container and sketch option records implement `@moonknob.Mergeable` so a
/// caller can layer `Preset < Config < Flat` overrides through one consistent
/// precedence policy without hand-writing per-field fallback chains.
pub using @moonknob {
  type Merge,
  type Wins,
  type Origin,
  type Provenance,
  type OnClash,
  trait Mergeable,
}

///|
/// Creates a fresh `@moonknob.Merge` accumulator with `wins` precedence
/// (`Wins::Extra` by default so later layers override earlier ones).
pub fn knob_merge(
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
) -> @moonknob.Merge {
  @moonknob.Merge::new(wins)
}

///|
/// Picks between `base` and an optional `extra` override under `merge`,
/// recording any clash on `name`.
pub fn[T : Eq] knob_pick(
  merge : @moonknob.Merge,
  name : String,
  base : T,
  extra : T?,
) -> T {
  merge.pick(name, base, extra)
}

///|
/// Merges two option records according to `wins` (`Wins::Extra` means `extra`
/// overrides `base`).
pub fn[T : @moonknob.Mergeable] merge_options(
  base : T,
  extra : T,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
  prefix~ : String = "",
) -> T {
  let merge = @moonknob.Merge::new(wins)
  merge.combine(base, extra, prefix~)
}

///|
/// Resolves an option record across up to three precedence layers:
/// `preset < config < flat`.
pub fn[T : @moonknob.Mergeable] resolve_options(
  preset : T,
  config? : T,
  flat? : T,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
  prefix~ : String = "",
) -> T {
  let merge = @moonknob.Merge::new(wins)
  let with_config = match config {
    Some(cfg) => merge.combine(preset, cfg, prefix~)
    None => preset
  }
  match flat {
    Some(ovr) => merge.combine(with_config, ovr, prefix~)
    None => with_config
  }
}
