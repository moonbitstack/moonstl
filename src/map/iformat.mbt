///|
pub impl[K : Eq, V : Eq] Eq for IndexMap[K, V] with fn equal(self, other) {
  if self.length() != other.length() {
    return false
  }
  for i in 0..<self.length() {
    if !self.entries[i].equal(other.entries[i]) {
      return false
    }
  }
  true
}

///|
pub extend IndexMap with Eq::{equal, not_equal}

///|
/// Order matters: two maps with the same pairs in a different order hash
/// differently, as they compare unequal.
pub impl[K : Hash, V : Hash] Hash for IndexMap[K, V] with fn hash_combine(
  self,
  hasher,
) {
  for entry in self.iter() {
    Hash::hash_combine(entry.0, hasher)
    Hash::hash_combine(entry.1, hasher)
  }
}

///|
pub extend IndexMap with Hash::{hash, hash_combine}

///|
pub impl[K : Show, V : Show] Show for IndexMap[K, V] with fn output(
  self,
  logger,
) {
  logger.write_string("{")
  let mut first = true
  for entry in self.iter() {
    if !first {
      logger.write_string(", ")
    }
    first = false
    entry.0.output(logger)
    logger.write_string(": ")
    entry.1.output(logger)
  }
  logger.write_string("}")
}

///|
pub extend IndexMap with Show::{to_string, output}

///|
pub impl[K : ToJson, V : ToJson] ToJson for IndexMap[K, V] with fn to_json(self) {
  let pairs : Array[Json] = []
  for entry in self.iter() {
    pairs.push(Json::array([Json(entry.0), Json(entry.1)]))
  }
  Json::array(pairs)
}

///|
pub extend IndexMap with ToJson::{to_json}

///|
pub impl[K : Hash + Eq + FromJson, V : FromJson] FromJson for IndexMap[K, V] with fn from_json(
  json,
  path,
) {
  guard json is Json::Array(items) else {
    raise JsonDecodeError((path, "IndexMap: expected an array of pairs"))
  }
  let map : IndexMap[K, V] = IndexMap::new()
  for i, item in items {
    guard item is Json::Array(pair) && pair.length() == 2 else {
      raise JsonDecodeError((path.add_index(i), "IndexMap: expected a pair"))
    }
    let key : K = FromJson::from_json(pair[0], path.add_index(i))
    let value : V = FromJson::from_json(pair[1], path.add_index(i))
    let _ = map.set(key, value)
  }
  map
}

///|
pub extend IndexMap with FromJson::{from_json}
