///|
/// Persistent structural-sharing hash map backed by a 32-way Hash Array Mapped
/// Trie (HAMT). Every update returns a new map sharing untouched subtrees with
/// previous versions in O(log32 N) time and space.
struct ImMap[K, V] {
  root : HamtNode[K, V]
  len : Int32
  seed : Int32
}

///|
/// An empty persistent map using `hash_seed` (deterministic default).
pub fn[K, V] ImMap::new(hash_seed~ : Int32 = @spec.hash_seed()) -> ImMap[K, V] {
  { root: Empty, len: 0, seed: hash_seed, }
}

///|
/// Builds a persistent map from an array view of key-value pairs.
pub fn[K : Hash + Eq, V] ImMap::from_array(
  entries : ArrayView[(K, V)],
  hash_seed~ : Int32 = @spec.hash_seed(),
) -> ImMap[K, V] {
  let mut m : ImMap[K, V] = ImMap::new(hash_seed~)
  for pair in entries {
    m = m.set(pair.0, pair.1)
  }
  m
}

///|
/// Builds a persistent map from an iterator of key-value pairs.
pub fn[K : Hash + Eq, V] ImMap::from_iter(
  entries : Iter[(K, V)],
  hash_seed~ : Int32 = @spec.hash_seed(),
) -> ImMap[K, V] {
  let mut m : ImMap[K, V] = ImMap::new(hash_seed~)
  for pair in entries {
    m = m.set(pair.0, pair.1)
  }
  m
}

///|
/// Looks up `key`, returning `None` if absent.
pub fn[K : Hash + Eq, V] ImMap::get(self : ImMap[K, V], key : K) -> V? {
  node_get(self.root, hash_key(self.seed, key), key, 0)
}

///|
/// Looks up `key`, aborting with caller location if absent.
#callsite(autofill(loc))
pub fn[K : Hash + Eq, V] ImMap::at(
  self : ImMap[K, V],
  key : K,
  loc~ : SourceLoc,
) -> V {
  match self.get(key) {
    Some(v) => v
    None => abort("\{loc}: moonstl: key not found in ImMap")
  }
}

///|
/// Indexing operator alias for `ImMap::at`.
#alias("_[_]")
pub fn[K : Hash + Eq, V] ImMap::index(self : ImMap[K, V], key : K) -> V {
  self.at(key)
}

///|
/// Whether `key` is present.
pub fn[K : Hash + Eq, V] ImMap::contains(self : ImMap[K, V], key : K) -> Bool {
  self.get(key) is Some(_)
}

///|
/// Returns a new map with `key` mapped to `value`, leaving `self` unchanged.
pub fn[K : Hash + Eq, V] ImMap::set(
  self : ImMap[K, V],
  key : K,
  value : V,
) -> ImMap[K, V] {
  let (root, added) = node_set(
    self.root,
    hash_key(self.seed, key),
    key,
    value,
    0,
  )
  { root, len: if added { self.len + 1 } else { self.len }, seed: self.seed, }
}

///|
/// Returns a new map without `key`, leaving `self` unchanged.
pub fn[K : Hash + Eq, V] ImMap::remove(
  self : ImMap[K, V],
  key : K,
) -> ImMap[K, V] {
  let (root, removed) = node_remove(self.root, hash_key(self.seed, key), key, 0)
  if !removed {
    self
  } else {
    { root, len: self.len - 1, seed: self.seed, }
  }
}

///|
/// Number of entries in the map.
pub fn[K, V] ImMap::length(self : ImMap[K, V]) -> Int32 {
  self.len
}

///|
/// Whether the map holds no entries.
pub fn[K, V] ImMap::is_empty(self : ImMap[K, V]) -> Bool {
  self.len == 0
}

///|
/// Returns all `(key, value)` pairs as an array.
pub fn[K, V] ImMap::to_array(self : ImMap[K, V]) -> Array[(K, V)] {
  let out : Array[(K, V)] = Array(capacity=self.len)
  ignore(
    node_visit(self.root, fn(p) {
      out.push(p)
      true
    }),
  )
  out
}

///|
/// Iterates `(key, value)` pairs.
pub fn[K, V] ImMap::iter(self : ImMap[K, V]) -> Iter[(K, V)] {
  self.to_array().iter()
}

///|
/// Iterates key-value pairs for `for k, v in map`.
pub fn[K, V] ImMap::iter2(self : ImMap[K, V]) -> Iter2[K, V] {
  Iter2(self.iter())
}

///|
/// Early-exit push traversal over `(K, V)` entries.
pub fn[K, V] ImMap::step_fold(
  self : ImMap[K, V],
  visit : ((K, V)) -> Bool,
) -> Unit {
  ignore(node_visit(self.root, visit))
}

///|
/// Returns a `@spec.StepFold[(K, V)]` view.
pub fn[K, V] ImMap::steps(self : ImMap[K, V]) -> @spec.StepFold[(K, V)] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub impl[K, V] @spec.Foldable for ImMap[K, V] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
/// Right-biased union: entries from `other` overwrite entries with equal keys.
pub fn[K : Hash + Eq, V] ImMap::union(
  self : ImMap[K, V],
  other : ImMap[K, V],
) -> ImMap[K, V] {
  let mut acc = self
  other.step_fold(fn(p) {
    acc = acc.set(p.0, p.1)
    true
  })
  acc
}

///|
/// Entries whose keys appear in both maps, keeping values from `self`.
pub fn[K : Hash + Eq, V] ImMap::intersection(
  self : ImMap[K, V],
  other : ImMap[K, V],
) -> ImMap[K, V] {
  let mut acc : ImMap[K, V] = ImMap::new(hash_seed=self.seed)
  self.step_fold(fn(p) {
    if other.contains(p.0) {
      acc = acc.set(p.0, p.1)
    }
    true
  })
  acc
}

///|
/// Entries present in `self` whose keys are absent from `other`.
pub fn[K : Hash + Eq, V] ImMap::difference(
  self : ImMap[K, V],
  other : ImMap[K, V],
) -> ImMap[K, V] {
  let mut acc = self
  other.step_fold(fn(p) {
    acc = acc.remove(p.0)
    true
  })
  acc
}

///|
pub impl[K : Hash + Eq, V : Eq] Eq for ImMap[K, V] with fn equal(self, other) {
  if self.len != other.len {
    return false
  }
  let mut same = true
  self.step_fold(fn(p) {
    match other.get(p.0) {
      Some(v) if v == p.1 => true
      _ => {
        same = false
        false
      }
    }
  })
  same
}

///|
pub extend ImMap with Eq::{equal, not_equal}

///|
pub impl[K, V] Default for ImMap[K, V] with fn default() {
  ImMap::new()
}

///|
pub extend ImMap with Default::{default}
