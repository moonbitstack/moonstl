///|
/// Statistics tracked by `Memoized[K, V]`.
#derive(Eq, Debug)
pub(all) struct MemoStats {
  hits : Int32
  misses : Int32
  capacity : Int32
  len : Int32
}

///|
pub extend MemoStats with Eq::{equal, not_equal}

///|
pub extend MemoStats with Debug::{to_repr}

///|
priv struct LruNode[K, V] {
  key : K
  val : V
  mut prev : Int32
  mut next : Int32
}

///|
/// Bounded or unbounded memoizing wrapper with O(1) LRU eviction.
pub struct Memoized[K, V] {
  priv compute : (K) -> V
  priv capacity : Int32
  priv index : Map[K, Int32]
  priv nodes : Array[LruNode[K, V]]
  priv free_slots : Array[Int32]
  priv mut head : Int32
  priv mut tail : Int32
  priv mut count : Int32
  priv mut hits : Int32
  priv mut misses : Int32
}

///|
/// Creates an unbounded memoized function.
pub fn[K : Hash + Eq, V] Memoized::new(f : (K) -> V) -> Memoized[K, V] {
  {
    compute: f,
    capacity: -1,
    index: Map([]),
    nodes: [],
    free_slots: [],
    head: -1,
    tail: -1,
    count: 0,
    hits: 0,
    misses: 0,
  }
}

///|
/// Creates an O(1) LRU-bounded memoized function, raising
/// `@spec.Refused::Capacity` if `capacity <= 0`.
pub fn[K : Hash + Eq, V] Memoized::new_lru(
  capacity~ : Int32,
  f : (K) -> V,
) -> Memoized[K, V] raise @spec.Refused {
  if capacity <= 0 {
    raise @spec.Refused::Capacity(got=capacity)
  }
  {
    compute: f,
    capacity,
    index: Map([], capacity~),
    nodes: [],
    free_slots: [],
    head: -1,
    tail: -1,
    count: 0,
    hits: 0,
    misses: 0,
  }
}

///|
fn[K, V] Memoized::detach(self : Memoized[K, V], slot : Int32) -> Unit {
  let prev = self.nodes[slot].prev
  let next = self.nodes[slot].next
  if prev >= 0 {
    self.nodes[prev].next = next
  } else {
    self.head = next
  }
  if next >= 0 {
    self.nodes[next].prev = prev
  } else {
    self.tail = prev
  }
  self.nodes[slot].prev = -1
  self.nodes[slot].next = -1
}

///|
fn[K, V] Memoized::push_front(self : Memoized[K, V], slot : Int32) -> Unit {
  self.nodes[slot].prev = -1
  self.nodes[slot].next = self.head
  if self.head >= 0 {
    self.nodes[self.head].prev = slot
  } else {
    self.tail = slot
  }
  self.head = slot
}

///|
/// Calls the memoized function for `key`, returning a cached value on hit or
/// computing, storing, and evicting the least-recently-used entry if full.
pub fn[K : Hash + Eq, V] Memoized::call(self : Memoized[K, V], key : K) -> V {
  match self.index.get(key) {
    Some(slot) => {
      self.hits = self.hits + 1
      if self.capacity > 0 && slot != self.head {
        self.detach(slot)
        self.push_front(slot)
      }
      self.nodes[slot].val
    }
    None => {
      self.misses = self.misses + 1
      let val = (self.compute)(key)
      if self.capacity > 0 && self.count >= self.capacity {
        let evict_slot = self.tail
        if evict_slot >= 0 {
          let old_key = self.nodes[evict_slot].key
          self.detach(evict_slot)
          let _ = self.index.remove(old_key)
          self.free_slots.push(evict_slot)
          self.count = self.count - 1
        }
      }
      let slot = match self.free_slots.pop() {
        Some(s) => {
          self.nodes[s] = { key, val, prev: -1, next: -1, }
          s
        }
        None => {
          let s = self.nodes.length()
          self.nodes.push({ key, val, prev: -1, next: -1, })
          s
        }
      }
      self.index[key] = slot
      self.push_front(slot)
      self.count = self.count + 1
      val
    }
  }
}

///|
/// Returns hit/miss/size statistics.
pub fn[K, V] Memoized::stats(self : Memoized[K, V]) -> MemoStats {
  {
    hits: self.hits,
    misses: self.misses,
    capacity: self.capacity,
    len: self.count,
  }
}

///|
/// Number of currently cached entries.
pub fn[K, V] Memoized::len(self : Memoized[K, V]) -> Int32 {
  self.count
}

///|
/// Clears all cached entries and resets hit/miss counters.
pub fn[K, V] Memoized::clear(self : Memoized[K, V]) -> Unit {
  self.index.clear()
  self.nodes.clear()
  self.free_slots.clear()
  self.head = -1
  self.tail = -1
  self.count = 0
  self.hits = 0
  self.misses = 0
}

///|
/// Returns an unbounded memoized closure `(K) -> V`.
pub fn[K : Hash + Eq, V] memoize(f : (K) -> V) -> (K) -> V {
  let m = Memoized::new(f)
  fn(k) { m.call(k) }
}

///|
/// Returns an O(1) LRU-bounded memoized closure `(K) -> V`, raising
/// `@spec.Refused::Capacity` if `capacity <= 0`.
pub fn[K : Hash + Eq, V] memoize_lru(
  capacity~ : Int32,
  f : (K) -> V,
) -> ((K) -> V) raise @spec.Refused {
  let m = Memoized::new_lru(capacity~, f)
  fn(k) { m.call(k) }
}

///|
/// Wraps `f` so it runs at most once; subsequent calls return the cached result.
pub fn[T] once_fn(f : () -> T) -> () -> T {
  let mut cached : T? = None
  fn() {
    match cached {
      Some(v) => v
      None => {
        let v = f()
        cached = Some(v)
        v
      }
    }
  }
}
