///| Collapsing dense logarithmic bin store and wire helpers for [`DDSketch`].

///|
priv struct DenseStore {
  mut bins : Array[Double]
  mut offset : Int32
  mut count : Double
  max_bins : Int32
}

///|
fn DenseStore::new(max_bins : Int32) -> DenseStore {
  { bins: [], offset: 0, count: 0.0, max_bins, }
}

///|
fn DenseStore::copy(self : DenseStore) -> DenseStore {
  {
    bins: self.bins.copy(),
    offset: self.offset,
    count: self.count,
    max_bins: self.max_bins,
  }
}

///|
fn DenseStore::clear(self : DenseStore) -> Unit {
  self.bins.clear()
  self.offset = 0
  self.count = 0.0
}

///|
fn DenseStore::add(self : DenseStore, index : Int32, weight : Double) -> Unit {
  if self.bins.is_empty() {
    self.bins.push(weight)
    self.offset = index
    self.count = weight
    return
  }
  let len = self.bins.length()
  let min_k = self.offset
  let max_k = self.offset + len - 1
  if index >= min_k && index <= max_k {
    self.bins[index - min_k] = self.bins[index - min_k] + weight
    self.count = self.count + weight
    return
  }
  let new_max = if index > max_k { index } else { max_k }
  let want_min = if index < min_k { index } else { min_k }
  let min_allowed = new_max - self.max_bins + 1
  let new_min = if want_min < min_allowed { min_allowed } else { want_min }
  let new_len = new_max - new_min + 1
  let next : Array[Double] = Array::make(new_len, 0.0)
  for i in 0..<len {
    let k = min_k + i
    let dst = if k < new_min { 0 } else { k - new_min }
    next[dst] = next[dst] + self.bins[i]
  }
  let dst = if index < new_min { 0 } else { index - new_min }
  next[dst] = next[dst] + weight
  self.bins = next
  self.offset = new_min
  self.count = self.count + weight
}

///|
fn DenseStore::merge(self : DenseStore, other : DenseStore) -> Unit {
  if other.bins.is_empty() {
    return
  }
  if self.bins.is_empty() {
    self.bins = other.bins.copy()
    self.offset = other.offset
    self.count = other.count
    return
  }
  let a_min = self.offset
  let a_max = self.offset + self.bins.length() - 1
  let b_min = other.offset
  let b_max = other.offset + other.bins.length() - 1
  let new_max = if a_max > b_max { a_max } else { b_max }
  let want_min = if a_min < b_min { a_min } else { b_min }
  let min_allowed = new_max - self.max_bins + 1
  let new_min = if want_min < min_allowed { min_allowed } else { want_min }
  let new_len = new_max - new_min + 1
  let next : Array[Double] = Array::make(new_len, 0.0)
  for i in 0..<self.bins.length() {
    let k = a_min + i
    let dst = if k < new_min { 0 } else { k - new_min }
    next[dst] = next[dst] + self.bins[i]
  }
  for i in 0..<other.bins.length() {
    let k = b_min + i
    let dst = if k < new_min { 0 } else { k - new_min }
    next[dst] = next[dst] + other.bins[i]
  }
  self.bins = next
  self.offset = new_min
  self.count = self.count + other.count
}

///|
fn DenseStore::key_at_rank_asc(self : DenseStore, rank : Double) -> Int32 {
  let mut acc = 0.0
  for i in 0..<self.bins.length() {
    acc = acc + self.bins[i]
    if acc >= rank {
      return self.offset + i
    }
  }
  self.offset + self.bins.length() - 1
}

///|
fn DenseStore::key_at_rank_desc(self : DenseStore, rank : Double) -> Int32 {
  let mut acc = 0.0
  let mut i = self.bins.length() - 1
  while i >= 0 {
    acc = acc + self.bins[i]
    if acc >= rank {
      return self.offset + i
    }
    i = i - 1
  }
  self.offset
}

///|
fn write_store(w : Writer, s : DenseStore) -> Unit {
  w.write_u32(s.offset.reinterpret_as_uint())
  w.write_double(s.count)
  w.write_u32(s.bins.length().reinterpret_as_uint())
  for v in s.bins {
    w.write_double(v)
  }
}

///|
fn read_store(r : Reader, max_bins : Int32) -> DenseStore raise @spec.Refused {
  let offset = r.read_u32().reinterpret_as_int()
  let count = r.read_double()
  let len = r.read_count(8)
  if len > max_bins {
    decode_failure()
  }
  let bins : Array[Double] = []
  for _ in 0..<len {
    bins.push(r.read_double())
  }
  { bins, offset, count, max_bins, }
}
