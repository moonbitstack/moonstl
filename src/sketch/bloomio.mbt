///|
/// The two knobs of a Bloom filter. A record rather than two parameters,
/// because callers change one of them far more often than both.
#derive(Eq, Debug)
pub(all) struct BloomOptions {
  /// The share of absent items that may be reported as present. `0.01` is
  /// Redis's default, where Guava's is `0.03`.
  false_positive_rate : Double
  /// Whether the filter grows past the expected item count.
  growth : Growth
}

///|
pub extend BloomOptions with Eq::{equal, not_equal}

///|
pub extend BloomOptions with Debug::{to_repr}

///|
/// The defaults: a false-positive rate of one in a hundred, the rate Guava and Redis ship, and a fixed bit array.
pub let bloom_options : BloomOptions = {
  false_positive_rate: 0.01,
  growth: Fixed,
}

///|
pub impl @moonknob.Mergeable for BloomOptions with fn merge_into(
  self,
  extra,
  merge,
  prefix,
) {
  let k_fpr = @moonknob.Merge::scoped_name(prefix, "false_positive_rate")
  let k_growth = @moonknob.Merge::scoped_name(prefix, "growth")
  {
    false_positive_rate: merge.pick(
      k_fpr,
      self.false_positive_rate,
      Some(extra.false_positive_rate),
    ),
    growth: merge.pick(k_growth, self.growth, Some(extra.growth)),
  }
}

///|
/// Resolves `BloomOptions` through `@moonknob.Merge` across `Preset < Config < Flat`.
pub fn BloomOptions::resolve(
  config? : BloomOptions,
  false_positive_rate? : Double,
  growth? : Growth,
  wins~ : @moonknob.Wins = @moonknob.Wins::Extra,
) -> BloomOptions {
  let base = match config {
    Some(cfg) => @spec.merge_options(bloom_options, cfg, wins~)
    None => bloom_options
  }
  let m = @moonknob.Merge::new(wins)
  {
    false_positive_rate: m.pick(
      "false_positive_rate",
      base.false_positive_rate,
      false_positive_rate,
    ),
    growth: m.pick("growth", base.growth, growth),
  }
}

///|
/// How a Bloom filter behaves once it holds more items than it was sized for.
#derive(Eq, Debug)
pub(all) enum Growth {
  /// Keep the same bit array. The false-positive rate degrades, and
  /// `estimated_false_positive_rate` reports what it has become. This is
  /// Guava's behaviour.
  Fixed
  /// Add a new, twice as large and half as tolerant layer, which is the
  /// layered scheme RedisBloom uses. The combined rate stays at the requested
  /// one; the cost is memory that grows with the item count.
  Scalable
}

///|
pub extend Growth with Eq::{equal, not_equal}

///|
pub extend Growth with Debug::{to_repr}

///|
/// The number of items the filter has taken in. An item the filter already
/// reported as present does not increase it, so this is the `n` of the rate
/// formula.
pub fn[T] BloomFilter::length(self : BloomFilter[T]) -> Int64 {
  self.items
}

///|
/// The number of items the filter is sized for, summed over layers.
pub fn[T] BloomFilter::capacity(self : BloomFilter[T]) -> Int32 {
  let mut total = 0
  for index in 0..<self.layers.length() {
    total = total + self.layers[index].capacity
  }
  total
}

///|
/// The number of bits in the filter, summed over layers.
pub fn[T] BloomFilter::bit_count(self : BloomFilter[T]) -> Int32 {
  let mut total = 0
  for index in 0..<self.layers.length() {
    total = total + self.layers[index].bit_count
  }
  total
}

///|
/// Whether the filter holds no items.
pub fn[T] BloomFilter::is_empty(self : BloomFilter[T]) -> Bool {
  self.items == 0
}

///|
/// Empties the filter, returning a scalable one to a single layer.
pub fn[T] BloomFilter::clear(self : BloomFilter[T]) -> Unit {
  while self.layers.length() > 1 {
    let _ = self.layers.pop()
  }
  let layer = self.layers[0]
  for word in 0..<layer.words.length() {
    layer.words[word] = 0UL
  }
  layer.items = 0
  self.layers[0] = layer
  self.items = 0
}

///|
/// A deep copy: the two filters share no bit array.
pub fn[T] BloomFilter::copy(self : BloomFilter[T]) -> BloomFilter[T] {
  let layers = Array::make(self.layers.length(), self.layers[0])
  for index in 0..<self.layers.length() {
    let layer = self.layers[index]
    layers[index] = {
      words: layer.words.copy(),
      bit_count: layer.bit_count,
      capacity: layer.capacity,
      items: layer.items,
      rate: layer.rate,
    }
  }
  {
    hash_seed: self.hash_seed,
    hashes: self.hashes,
    expected_items: self.expected_items,
    false_positive_rate: self.false_positive_rate,
    growth: self.growth,
    layers,
    items: self.items,
  }
}

///|
/// The filter as bytes: magic, version, seed, shape, then each layer's words
/// little-endian. A decoded filter answers exactly as the one that encoded it.
pub fn[T] BloomFilter::encode(self : BloomFilter[T]) -> Bytes {
  let writer = Writer::new()
  writer.write_u32(MAGIC_BLOOM)
  writer.write_byte(FORMAT_VERSION)
  writer.write_u32(self.hash_seed.reinterpret_as_uint())
  writer.write_u32(self.expected_items.reinterpret_as_uint())
  writer.write_double(self.false_positive_rate)
  let growth_byte = if self.growth is Fixed { 0 } else { 1 }
  writer.write_byte(growth_byte)
  writer.write_u32(self.hashes.reinterpret_as_uint())
  writer.write_i64(self.items)
  writer.write_u32(self.layers.length().reinterpret_as_uint())
  for index in 0..<self.layers.length() {
    let layer = self.layers[index]
    writer.write_u32(layer.capacity.reinterpret_as_uint())
    writer.write_double(layer.rate)
    writer.write_i64(layer.items)
    writer.write_u32(layer.words.length().reinterpret_as_uint())
    for word in 0..<layer.words.length() {
      writer.write_u64(layer.words[word])
    }
  }
  writer.to_bytes()
}

///|
/// Reads a filter back from the bytes `encode` wrote, refusing anything that is not one of its states.
pub fn[T] BloomFilter::decode(
  view : BytesView,
) -> BloomFilter[T] raise @spec.Refused {
  let reader = Reader::new(view)
  reader.read_header(MAGIC_BLOOM)
  let seed = reader.read_u32().reinterpret_as_int()
  let expected_items = reader.read_u32().reinterpret_as_int()
  let rate = reader.read_double()
  let growth = match reader.read_byte() {
    0 => Fixed
    1 => Scalable
    _ => decode_failure()
  }
  let hashes = reader.read_u32().reinterpret_as_int()
  let items = reader.read_i64()
  let layer_count = reader.read_count(24)
  if expected_items <= 0 ||
    !(rate > 0.0) ||
    !(rate < 1.0) ||
    hashes < 1 ||
    hashes > 64 ||
    layer_count < 1 ||
    items < 0 {
    decode_failure()
  }
  let layers = Array::make(layer_count, {
    words: [],
    bit_count: 0,
    capacity: 0,
    items: 0,
    rate: 1.0,
  })
  for index in 0..<layer_count {
    let capacity = reader.read_u32().reinterpret_as_int()
    let layer_rate = reader.read_double()
    let layer_items = reader.read_i64()
    let word_count = reader.read_count(8)
    if capacity <= 0 ||
      word_count < 1 ||
      !(layer_rate > 0.0) ||
      !(layer_rate < 1.0) ||
      layer_items < 0 {
      decode_failure()
    }
    let words = Array::make(word_count, 0UL)
    for word in 0..<word_count {
      words[word] = reader.read_u64()
    }
    layers[index] = {
      words,
      bit_count: word_count * 64,
      capacity,
      items: layer_items,
      rate: layer_rate,
    }
  }
  reader.expect_end()
  {
    hash_seed: seed,
    hashes,
    expected_items,
    false_positive_rate: rate,
    growth,
    layers,
    items,
  }
}

///|
pub impl[T] Eq for BloomFilter[T] with fn equal(self, other) {
  self.hash_seed == other.hash_seed &&
  self.hashes == other.hashes &&
  self.expected_items == other.expected_items &&
  self.false_positive_rate == other.false_positive_rate &&
  self.growth == other.growth &&
  self.items == other.items &&
  self.layers.length() == other.layers.length() &&
  ({
    let mut same = true
    for index in 0..<self.layers.length() {
      let left = self.layers[index]
      let right = other.layers[index]
      if left.bit_count != right.bit_count ||
        left.capacity != right.capacity ||
        left.items != right.items ||
        left.rate != right.rate {
        same = false
      } else {
        for word in 0..<left.words.length() {
          if left.words[word] != right.words[word] {
            same = false
          }
        }
      }
    }
    same
  })
}

///|
pub impl[T] Hash for BloomFilter[T] with fn hash_combine(self, hasher) {
  hasher.combine(self.encode())
}

///|
pub extend BloomFilter with Eq::{equal, not_equal}

///|
pub extend BloomFilter with Hash::{hash, hash_combine}

///|
pub impl[T] Show for BloomFilter[T] with fn output(self, logger) {
  logger.write_string(
    "BloomFilter(bits=\{self.bit_count()}, hashes=\{self.hashes}, items=\{self.items})",
  )
}

///|
pub extend BloomFilter with Show::{to_string, output}
