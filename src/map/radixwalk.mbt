///|
fn[T] RadixTree::collect(
  self : RadixTree[T],
  node : Int32,
  prefix : String,
  into : Array[(String, T)],
) -> Unit {
  match self.values[node] {
    Some(value) => into.push((prefix, value))
    None => ()
  }
  let children : Array[(Char, Int32)] = []
  for (ch, child) in self.children[node].iter() {
    children.push((ch, child))
  }
  children.sort_by((a, b) => a.0.compare(b.0))
  for (_, child) in children {
    self.collect(child, prefix + radix_text(self.labels[child][:]), into)
  }
}

///|
/// The keys under `prefix`, in character order.
pub fn[T] RadixTree::iter_prefix(
  self : RadixTree[T],
  prefix : StringView,
) -> Iter[(String, T)] {
  let chars = radix_chars(prefix)
  let (node, at) = self.walk(chars)
  let found : Array[(String, T)] = []
  if at == chars.length() {
    self.collect(node, prefix.to_owned(), found)
  }
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor >= found.length() {
      None
    } else {
      let entry = found[cursor]
      cursor = cursor + 1
      Some(entry)
    }
  })
}

///|
/// Every stored key that begins with `prefix`, in tree order.
pub fn[T] RadixTree::keys_with_prefix(
  self : RadixTree[T],
  prefix : StringView,
) -> Array[String] {
  let found : Array[String] = []
  for (key, _) in self.iter_prefix(prefix) {
    found.push(key)
  }
  found
}

///|
/// How many stored keys start with `prefix`.
pub fn[T] RadixTree::prefix_count(
  self : RadixTree[T],
  prefix : StringView,
) -> Int32 {
  let chars = radix_chars(prefix)
  let (node, at) = self.walk(chars)
  if at != chars.length() {
    return 0
  }
  self.count_under(node)
}

///|
fn[T] RadixTree::count_under(self : RadixTree[T], node : Int32) -> Int32 {
  let mut count = match self.values[node] {
    Some(_) => 1
    None => 0
  }
  for (_, child) in self.children[node].iter() {
    count = count + self.count_under(child)
  }
  count
}

///|
/// Every stored key and its value, in tree order.
pub fn[T] RadixTree::iter(self : RadixTree[T]) -> Iter[(String, T)] {
  self.iter_prefix("")
}

///|
/// Every stored key and its value, in tree order, as a new array.
pub fn[T] RadixTree::to_array(self : RadixTree[T]) -> Array[(String, T)] {
  let found : Array[(String, T)] = []
  self.collect(0, "", found)
  found
}

///|
/// How many keys are stored.
pub fn[T] RadixTree::length(self : RadixTree[T]) -> Int32 {
  self.entries
}

///|
/// Whether no key is stored.
pub fn[T] RadixTree::is_empty(self : RadixTree[T]) -> Bool {
  self.entries == 0
}

///|
/// Removes every key, leaving the root.
pub fn[T] RadixTree::clear(self : RadixTree[T]) -> Unit {
  self.labels.clear()
  self.labels.push([])
  self.children.clear()
  self.children.push(Map([]))
  self.values.clear()
  self.values.push(None)
  self.entries = 0
}

///|
/// A copy that shares nothing with the original: a write to either is invisible to the other.
pub fn[T] RadixTree::copy(self : RadixTree[T]) -> RadixTree[T] {
  let labels : Array[Array[Char]] = []
  for label in self.labels {
    labels.push(label.copy())
  }
  let children : Array[Map[Char, Int32]] = []
  for node in self.children {
    let copy : Map[Char, Int32] = Map([])
    for (ch, child) in node.iter() {
      copy.set(ch, child)
    }
    children.push(copy)
  }
  { labels, children, values: self.values.copy(), entries: self.entries, }
}

///|
pub impl[T : Show] Show for RadixTree[T] with fn output(self, logger) {
  logger.write_string("{")
  let mut first = true
  for (key, value) in self.iter() {
    if !first {
      logger.write_string(", ")
    }
    first = false
    logger.write_string(key)
    logger.write_string(": ")
    value.output(logger)
  }
  logger.write_string("}")
}

///|
pub extend RadixTree with Show::{to_string, output}
