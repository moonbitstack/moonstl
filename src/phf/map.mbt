///|
/// A table whose hash was computed while it was built, so a lookup is one hash,
/// one displacement table read and one comparison — there is no probe sequence
/// to walk and no cluster to fall into. The layout is a value, which is what
/// lets a generated module carry one as a literal; `from_layout` re-derives
/// every slot from the keys and refuses a layout that does not fit them.
///
/// ```mbt check
/// test {
///   let builder : @phf.PhfBuilder[String, Int32] = @phf.PhfBuilder::new()
///   builder.entry("a", 1)
///   builder.entry("b", 2)
///   let table = builder.build()
///   assert_true(table.get("a") == Some(1))
///   assert_true(table.get("b") == Some(2))
///   assert_true(table.get("c") == None)
///   assert_true(table.length() == 2)
/// }
/// ```
pub struct PhfMap[K, V] {
  layout : PhfLayout
  keys : Array[K]
  values : Array[V]
  index : PhfIndex
}

///|
/// Rebuilds the slot table from the keys and checks that the layout describes
/// them: the entries are taken in declaration order, so their indices are the
/// ones a built table would have.
fn[K : PhfKey, V] build_index(
  layout : PhfLayout,
  entries : Array[(K, V)],
) -> PhfIndex raise @spec.Refused {
  let owner = FixedArray::make(layout.table_len, -1)
  for i, entry in entries {
    let hash = phf_hash(PhfKey::to_bytes(entry.0), layout.salt)
    let bucket = phf_bucket(hash, layout.buckets)
    let slot = slot_for(layout, hash, bucket)
    if slot < 0 || slot >= layout.table_len || owner[slot] >= 0 {
      raise @spec.Refused::Incompatible
    }
    owner[slot] = i
  }
  make_index(owner, layout)
}

///|
/// A table from a layout and its entries. The entries are hashed again, so a
/// layout that does not describe them — a stale generated table, a hand-written
/// literal that drifted — is refused instead of answering wrongly.
pub fn[K : PhfKey, V] PhfMap::from_layout(
  layout : PhfLayout,
  entries : Array[(K, V)],
) -> PhfMap[K, V] raise @spec.Refused {
  if layout.length != entries.length() {
    raise @spec.Refused::Incompatible
  }
  let index = build_index(layout, entries)
  let keys : Array[K] = []
  let values : Array[V] = []
  for entry in entries {
    keys.push(entry.0)
    values.push(entry.1)
  }
  { layout, keys, values, index, }
}

///|
/// The value stored under `key`, or `None`; the hash is already in the layout, so the lookup is one probe and one comparison.
pub fn[K : PhfKey + Eq, V] PhfMap::get(self : PhfMap[K, V], key : K) -> V? {
  self.get_entry(key).map(entry => entry.1)
}

///|
/// The value stored under `key`; aborts with callsite location when absent.
#callsite(autofill(loc))
pub fn[K : PhfKey + Eq, V] PhfMap::at(
  self : PhfMap[K, V],
  key : K,
  loc~ : SourceLoc,
) -> V {
  match self.get(key) {
    Some(v) => v
    None => abort("\{loc}: moonstl: PhfMap key not found")
  }
}

///|
/// Indexing operator alias for `PhfMap::at`.
#alias("_[_]")
pub fn[K : PhfKey + Eq, V] PhfMap::fetch(self : PhfMap[K, V], key : K) -> V {
  self.at(key)
}

///|
/// The key and the value under `key`, which hands back the key the table
/// actually holds.
pub fn[K : PhfKey + Eq, V] PhfMap::get_key_value(
  self : PhfMap[K, V],
  key : K,
) -> (K, V)? {
  self.get_entry(key)
}

///|
/// Where `key` sits among the entries, which is also the position it was
/// declared in.
fn[K : PhfKey + Eq, V] PhfMap::position(self : PhfMap[K, V], key : K) -> Int32? {
  let hash = phf_hash(PhfKey::to_bytes(key), self.layout.salt)
  let bucket = phf_bucket(hash, self.layout.buckets)
  let slot = slot_for(self.layout, hash, bucket)
  match self.index.lookup(slot) {
    Some(at) if self.keys[at] == key => Some(at)
    _ => None
  }
}

///|
fn[K : PhfKey + Eq, V] PhfMap::get_entry(
  self : PhfMap[K, V],
  key : K,
) -> (K, V)? {
  self.position(key).map(at => (self.keys[at], self.values[at]))
}

///|
/// Whether `key` is one of the table's keys.
pub fn[K : PhfKey + Eq, V] PhfMap::contains(
  self : PhfMap[K, V],
  key : K,
) -> Bool {
  self.get_entry(key) is Some(_)
}

///|
/// The key the table holds that compares equal to `key`, or `None`; a lookup by a borrowed form hands back the owned one.
pub fn[K : PhfKey + Eq, V] PhfMap::get_key(self : PhfMap[K, V], key : K) -> K? {
  match self.get_entry(key) {
    Some(entry) => Some(entry.0)
    None => None
  }
}

///|
/// The entry at a stored index, which is the order the builder took the entries
/// in.
pub fn[K, V] PhfMap::get_index(self : PhfMap[K, V], index : Int32) -> (K, V)? {
  if index < 0 || index >= self.keys.length() {
    None
  } else {
    Some((self.keys[index], self.values[index]))
  }
}

///|
/// The keys in layout order, which is neither insertion order nor sorted order.
pub fn[K, V] PhfMap::keys(self : PhfMap[K, V]) -> Iter[K] {
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= self.keys.length() {
      None
    } else {
      let key = self.keys[cursor]
      cursor = cursor + 1
      Some(key)
    }
  })
}

///|
/// The values in layout order.
pub fn[K, V] PhfMap::values(self : PhfMap[K, V]) -> Iter[V] {
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= self.values.length() {
      None
    } else {
      let value = self.values[cursor]
      cursor = cursor + 1
      Some(value)
    }
  })
}

///|
/// The entries in layout order.
pub fn[K, V] PhfMap::iter(self : PhfMap[K, V]) -> Iter[(K, V)] {
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= self.keys.length() {
      None
    } else {
      let entry = (self.keys[cursor], self.values[cursor])
      cursor = cursor + 1
      Some(entry)
    }
  })
}

///|
/// How many entries the table holds.
pub fn[K, V] PhfMap::length(self : PhfMap[K, V]) -> Int32 {
  self.keys.length()
}

///|
/// Whether the table holds no entry.
pub fn[K, V] PhfMap::is_empty(self : PhfMap[K, V]) -> Bool {
  self.keys.length() == 0
}

///|
/// A copy of the layout the table was built from, which is what a generated module carries as a literal.
pub fn[K, V] PhfMap::layout(self : PhfMap[K, V]) -> PhfLayout {
  copy_layout(self.layout)
}

///|
/// A copy that owns its entries: a change to either table is invisible to the other. The layout is shared, and it never changes.
pub fn[K, V] PhfMap::copy(self : PhfMap[K, V]) -> PhfMap[K, V] {
  {
    layout: copy_layout(self.layout),
    keys: self.keys.copy(),
    values: self.values.copy(),
    index: self.index,
  }
}

///|
/// A set with the same layout as `PhfMap`, holding only the keys.
///
/// ```mbt check
/// test {
///   let builder : @phf.PhfBuilder[String, Unit] = @phf.PhfBuilder::new()
///   builder.entry("in", ())
///   let set = builder.build_set()
///   assert_true(set.contains("in"))
///   assert_true(!set.contains("out"))
/// }
/// ```
pub struct PhfSet[K] {
  map : PhfMap[K, Unit]
}

///|
/// A set from a layout and its keys, refused when the layout does not describe
/// them; what `#phf.set` generates.
pub fn[K : PhfKey] PhfSet::from_layout(
  layout : PhfLayout,
  keys : Array[K],
) -> PhfSet[K] raise @spec.Refused {
  { map: PhfMap::from_layout(layout, keys.map(key => (key, ()))), }
}

///|
/// Whether `key` is one of the set's keys.
pub fn[K : PhfKey + Eq] PhfSet::contains(self : PhfSet[K], key : K) -> Bool {
  self.map.contains(key)
}

///|
/// The keys in layout order.
pub fn[K] PhfSet::iter(self : PhfSet[K]) -> Iter[K] {
  self.map.keys()
}

///|
/// How many keys the set holds.
pub fn[K] PhfSet::length(self : PhfSet[K]) -> Int32 {
  self.map.length()
}

///|
/// Whether the set holds no key.
pub fn[K] PhfSet::is_empty(self : PhfSet[K]) -> Bool {
  self.map.is_empty()
}

///|
/// The key at position `index` in layout order, or `None` past the last one.
pub fn[K] PhfSet::get_index(self : PhfSet[K], index : Int32) -> K? {
  match self.map.get_index(index) {
    Some(entry) => Some(entry.0)
    None => None
  }
}
