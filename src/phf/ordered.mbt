///|
/// Builds a perfect hash table from the entries it is given. A key may appear
/// once: the second `entry` for the same key is refused, because a table with
/// two entries in one bucket would have no displacement that places both.
///
/// ```mbt check
/// test {
///   let builder : @phf.PhfBuilder[String, Int32] = @phf.PhfBuilder::new()
///   builder.entry("x", 1)
///   let refused = try {
///     builder.entry("x", 2)
///     Ok(())
///   } catch {
///     @spec.Refused::DuplicateValue => Err(true)
///     _ => Err(false)
///   }
///   assert_true(refused == Err(true))
/// }
/// ```
pub struct PhfBuilder[K, V] {
  options : PhfOptions
  keys : Array[K]
  values : Array[V]
  seen : Map[Bytes, Unit]
}

///|
/// A builder that lays keys out under `phf_options`.
pub fn[K, V] PhfBuilder::new(
  phf_options~ : PhfOptions = phf_options,
) -> PhfBuilder[K, V] {
  { options: phf_options, keys: [], values: [], seen: Map([]), }
}

///|
/// Adds a key with its value, refusing a key the builder already holds with `Refused::DuplicateValue`.
pub fn[K : PhfKey, V] PhfBuilder::entry(
  self : PhfBuilder[K, V],
  key : K,
  value : V,
) -> Unit raise @spec.Refused {
  let bytes = PhfKey::to_bytes(key)
  if self.seen.contains(bytes) {
    raise @spec.Refused::DuplicateValue
  }
  self.seen.set(bytes, ())
  self.keys.push(key)
  self.values.push(value)
}

///|
/// The table. The search is deterministic for a fixed seed and entry order, so
/// the same entries give the same layout on every machine and every backend.
pub fn[K : PhfKey, V] PhfBuilder::build(
  self : PhfBuilder[K, V],
) -> PhfMap[K, V] raise @spec.Refused {
  let key_bytes : Array[Bytes] = []
  for key in self.keys {
    key_bytes.push(PhfKey::to_bytes(key))
  }
  let layout = match
    search_layout(key_bytes, self.options.build, self.options.seed) {
    Some(layout) => layout
    None => raise @spec.Refused::TooMany(limit=self.keys.length())
  }
  let entries : Array[(K, V)] = []
  for i in 0..<self.keys.length() {
    entries.push((self.keys[i], self.values[i]))
  }
  PhfMap::from_layout(layout, entries)
}

///|
/// How many keys the builder holds.
pub fn[K, V] PhfBuilder::length(self : PhfBuilder[K, V]) -> Int32 {
  self.keys.length()
}

///|
/// The table as MoonBit source: the layout literal and the entries, so a
/// generated module compiles the table in instead of building it at start-up.
pub fn[K : PhfKey + Show, V : Show] PhfBuilder::build_source(
  self : PhfBuilder[K, V],
  name~ : String,
) -> String raise @spec.Refused {
  let table = self.build()
  let layout = table.layout
  let mut out = "@phf.PhfMap::from_layout(\{name}_layout, ["
  let mut first = true
  for entry in table.iter() {
    if !first {
      out = out + ", "
    }
    first = false
    out = out +
      "(" +
      Show::to_string(entry.0) +
      ", " +
      Show::to_string(entry.1) +
      ")"
  }
  out = out + "])"
  let header = "let \{name}_layout : @phf.PhfLayout = { build: \{layout.build}, salt: \{layout.salt}, buckets: \{layout.buckets}, table_len: \{layout.table_len}, length: \{layout.length}, disps: [" +
    disps_source(layout.disps) +
    "] }\n"
  header + out
}

///|
fn disps_source(disps : Array[Int32]) -> String {
  let mut out = ""
  for i, value in disps {
    if i > 0 {
      out = out + ", "
    }
    out = out + value.to_string()
  }
  out
}

///|
/// Lays the keys out and returns a set of them; the values the builder was given are dropped.
pub fn[K : PhfKey, V] PhfBuilder::build_set(
  self : PhfBuilder[K, V],
) -> PhfSet[K] raise @spec.Refused {
  let map = self.build()
  let entries : Array[(K, Unit)] = []
  for key in map.keys() {
    entries.push((key, ()))
  }
  { map: PhfMap::from_layout(map.layout, entries), }
}

///|
/// A map that also reports the position its key was declared in, which is what
/// a generated table wants when the order in the source is the order a reader
/// should see.
///
/// ```mbt check
/// test {
///   let builder : @phf.PhfBuilder[String, Int32] = @phf.PhfBuilder::new()
///   builder.entry("b", 2)
///   builder.entry("a", 1)
///   let table = builder.build_ordered()
///   assert_true(table.index("b") == Some(0))
///   assert_true(table.index("a") == Some(1))
///   assert_true(table.get("a") == Some(1))
/// }
/// ```
pub struct PhfOrderedMap[K, V] {
  map : PhfMap[K, V]
}

///|
/// Lays the keys out and returns a table that keeps the order the entries were added in.
pub fn[K : PhfKey, V] PhfBuilder::build_ordered(
  self : PhfBuilder[K, V],
) -> PhfOrderedMap[K, V] raise @spec.Refused {
  { map: self.build(), }
}

///|
/// An ordered map from a layout and its entries in declaration order, refused
/// when the layout does not describe them; what `#phf.ordered_map` generates.
pub fn[K : PhfKey, V] PhfOrderedMap::from_layout(
  layout : PhfLayout,
  entries : Array[(K, V)],
) -> PhfOrderedMap[K, V] raise @spec.Refused {
  { map: PhfMap::from_layout(layout, entries), }
}

///|
/// The value stored under `key`, or `None`.
pub fn[K : PhfKey + Eq, V] PhfOrderedMap::get(
  self : PhfOrderedMap[K, V],
  key : K,
) -> V? {
  self.map.get(key)
}

///|
/// The value stored under `key`; aborts with callsite location when absent.
#callsite(autofill(loc))
pub fn[K : PhfKey + Eq, V] PhfOrderedMap::at(
  self : PhfOrderedMap[K, V],
  key : K,
  loc~ : SourceLoc,
) -> V {
  match self.get(key) {
    Some(v) => v
    None => abort("\{loc}: moonstl: PhfOrderedMap key not found")
  }
}

///|
/// Indexing operator alias for `PhfOrderedMap::at`.
#alias("_[_]")
pub fn[K : PhfKey + Eq, V] PhfOrderedMap::fetch(
  self : PhfOrderedMap[K, V],
  key : K,
) -> V {
  self.at(key)
}

///|
/// Whether `key` is one of the table's keys.
pub fn[K : PhfKey + Eq, V] PhfOrderedMap::contains(
  self : PhfOrderedMap[K, V],
  key : K,
) -> Bool {
  self.map.contains(key)
}

///|
/// The declaration position of `key`.
pub fn[K : PhfKey + Eq, V] PhfOrderedMap::index(
  self : PhfOrderedMap[K, V],
  key : K,
) -> Int32? {
  self.map.position(key)
}

///|
/// The entry at position `index` in insertion order, or `None` past the last one.
pub fn[K, V] PhfOrderedMap::get_index(
  self : PhfOrderedMap[K, V],
  index : Int32,
) -> (K, V)? {
  self.map.get_index(index)
}

///|
/// The entries in insertion order.
pub fn[K, V] PhfOrderedMap::iter(self : PhfOrderedMap[K, V]) -> Iter[(K, V)] {
  self.map.iter()
}

///|
/// The keys in insertion order.
pub fn[K, V] PhfOrderedMap::keys(self : PhfOrderedMap[K, V]) -> Iter[K] {
  self.map.keys()
}

///|
/// The values in insertion order.
pub fn[K, V] PhfOrderedMap::values(self : PhfOrderedMap[K, V]) -> Iter[V] {
  self.map.values()
}

///|
/// How many entries the table holds.
pub fn[K, V] PhfOrderedMap::length(self : PhfOrderedMap[K, V]) -> Int32 {
  self.map.length()
}

///|
/// Whether the table holds no entry.
pub fn[K, V] PhfOrderedMap::is_empty(self : PhfOrderedMap[K, V]) -> Bool {
  self.map.is_empty()
}

///|
/// A set whose elements keep the order they were declared in.
pub struct PhfOrderedSet[K] {
  map : PhfMap[K, Unit]
}

///|
/// Lays the keys out and returns a set that keeps the order the keys were added in.
pub fn[K : PhfKey, V] PhfBuilder::build_ordered_set(
  self : PhfBuilder[K, V],
) -> PhfOrderedSet[K] raise @spec.Refused {
  { map: self.build_set().map, }
}

///|
/// An ordered set from a layout and its keys in declaration order, refused when
/// the layout does not describe them; what `#phf.ordered_set` generates.
pub fn[K : PhfKey] PhfOrderedSet::from_layout(
  layout : PhfLayout,
  keys : Array[K],
) -> PhfOrderedSet[K] raise @spec.Refused {
  { map: PhfMap::from_layout(layout, keys.map(key => (key, ()))), }
}

///|
/// Whether `key` is one of the set's keys.
pub fn[K : PhfKey + Eq] PhfOrderedSet::contains(
  self : PhfOrderedSet[K],
  key : K,
) -> Bool {
  self.map.contains(key)
}

///|
/// The position `key` was added at, or `None` when the set does not hold it.
pub fn[K : PhfKey + Eq] PhfOrderedSet::index(
  self : PhfOrderedSet[K],
  key : K,
) -> Int32? {
  self.map.position(key)
}

///|
/// The key at position `index` in insertion order, or `None` past the last one.
pub fn[K] PhfOrderedSet::get_index(
  self : PhfOrderedSet[K],
  index : Int32,
) -> K? {
  match self.map.get_index(index) {
    Some(entry) => Some(entry.0)
    None => None
  }
}

///|
/// The keys in insertion order.
pub fn[K] PhfOrderedSet::iter(self : PhfOrderedSet[K]) -> Iter[K] {
  self.map.keys()
}

///|
/// How many keys the set holds.
pub fn[K] PhfOrderedSet::length(self : PhfOrderedSet[K]) -> Int32 {
  self.map.length()
}

///|
/// Whether the set holds no key.
pub fn[K] PhfOrderedSet::is_empty(self : PhfOrderedSet[K]) -> Bool {
  self.map.is_empty()
}
