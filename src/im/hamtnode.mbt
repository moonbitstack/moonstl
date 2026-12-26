///|
priv enum HamtNode[K, V] {
  Empty
  Leaf(UInt32, K, V)
  Collision(UInt32, Array[(K, V)])
  Bitmap(UInt32, Array[HamtNode[K, V]])
}

///|
fn[K : Hash] hash_key(seed : Int32, key : K) -> UInt32 {
  let hasher = Hasher(seed~)
  Hash::hash_combine(key, hasher)
  hasher.finalize().reinterpret_as_uint()
}

///|
fn bit_pos(hash : UInt32, shift : Int32) -> UInt32 {
  1U << ((hash >> shift) & 31U).reinterpret_as_int()
}

///|
fn bitmap_index(bitmap : UInt32, bit : UInt32) -> Int32 {
  (bitmap & (bit - 1U)).popcnt()
}

///|
fn[T] array_replace(arr : Array[T], idx : Int32, val : T) -> Array[T] {
  let out = arr.copy()
  out[idx] = val
  out
}

///|
fn[T] array_insert(arr : Array[T], idx : Int32, val : T) -> Array[T] {
  let out : Array[T] = Array(capacity=arr.length() + 1)
  for i in 0..<idx {
    out.push(arr[i])
  }
  out.push(val)
  for i in idx..<arr.length() {
    out.push(arr[i])
  }
  out
}

///|
fn[T] array_remove(arr : Array[T], idx : Int32) -> Array[T] {
  let out : Array[T] = Array(capacity=arr.length() - 1)
  for i in 0..<arr.length() {
    if i != idx {
      out.push(arr[i])
    }
  }
  out
}

///|
fn[K : Eq, V] node_get(
  node : HamtNode[K, V],
  hash : UInt32,
  key : K,
  shift : Int32,
) -> V? {
  match node {
    Empty => None
    Leaf(h, k, v) => if h == hash && k == key { Some(v) } else { None }
    Collision(h, pairs) => {
      if h != hash {
        return None
      }
      for p in pairs {
        if p.0 == key {
          return Some(p.1)
        }
      }
      None
    }
    Bitmap(bm, children) => {
      let bit = bit_pos(hash, shift)
      if (bm & bit) == 0U {
        None
      } else {
        node_get(children[bitmap_index(bm, bit)], hash, key, shift + 5)
      }
    }
  }
}

///|
fn[K, V] merge_leaves(
  h1 : UInt32,
  k1 : K,
  v1 : V,
  h2 : UInt32,
  k2 : K,
  v2 : V,
  shift : Int32,
) -> HamtNode[K, V] {
  if shift >= 35 || h1 == h2 {
    return Collision(h1, [(k1, v1), (k2, v2)])
  }
  let b1 = bit_pos(h1, shift)
  let b2 = bit_pos(h2, shift)
  if b1 == b2 {
    Bitmap(b1, [merge_leaves(h1, k1, v1, h2, k2, v2, shift + 5)])
  } else if b1 < b2 {
    Bitmap(b1 | b2, [Leaf(h1, k1, v1), Leaf(h2, k2, v2)])
  } else {
    Bitmap(b1 | b2, [Leaf(h2, k2, v2), Leaf(h1, k1, v1)])
  }
}

///|
fn[K : Eq, V] node_set(
  node : HamtNode[K, V],
  hash : UInt32,
  key : K,
  value : V,
  shift : Int32,
) -> (HamtNode[K, V], Bool) {
  match node {
    Empty => (Leaf(hash, key, value), true)
    Leaf(h, k, v) =>
      if h == hash && k == key {
        (Leaf(hash, key, value), false)
      } else {
        (merge_leaves(h, k, v, hash, key, value, shift), true)
      }
    Collision(h, pairs) =>
      if h == hash {
        for i in 0..<pairs.length() {
          if pairs[i].0 == key {
            return (Collision(h, array_replace(pairs, i, (key, value))), false)
          }
        }
        let next = pairs.copy()
        next.push((key, value))
        (Collision(h, next), true)
      } else {
        let b1 = bit_pos(h, shift)
        let b2 = bit_pos(hash, shift)
        if b1 == b2 {
          let (child, added) = node_set(
            Collision(h, pairs),
            hash,
            key,
            value,
            shift + 5,
          )
          (Bitmap(b1, [child]), added)
        } else if b1 < b2 {
          (Bitmap(b1 | b2, [Collision(h, pairs), Leaf(hash, key, value)]), true)
        } else {
          (Bitmap(b1 | b2, [Leaf(hash, key, value), Collision(h, pairs)]), true)
        }
      }
    Bitmap(bm, children) => {
      let bit = bit_pos(hash, shift)
      let idx = bitmap_index(bm, bit)
      if (bm & bit) == 0U {
        (
          Bitmap(bm | bit, array_insert(children, idx, Leaf(hash, key, value))),
          true,
        )
      } else {
        let (child, added) = node_set(
          children[idx],
          hash,
          key,
          value,
          shift + 5,
        )
        (Bitmap(bm, array_replace(children, idx, child)), added)
      }
    }
  }
}

///|
fn[K : Eq, V] node_remove(
  node : HamtNode[K, V],
  hash : UInt32,
  key : K,
  shift : Int32,
) -> (HamtNode[K, V], Bool) {
  match node {
    Empty => (Empty, false)
    Leaf(h, k, _) =>
      if h == hash && k == key {
        (Empty, true)
      } else {
        (node, false)
      }
    Collision(h, pairs) => {
      if h != hash {
        return (node, false)
      }
      for i in 0..<pairs.length() {
        if pairs[i].0 == key {
          let rem = array_remove(pairs, i)
          if rem.length() == 1 {
            return (Leaf(h, rem[0].0, rem[0].1), true)
          }
          return (Collision(h, rem), true)
        }
      }
      (node, false)
    }
    Bitmap(bm, children) => {
      let bit = bit_pos(hash, shift)
      if (bm & bit) == 0U {
        return (node, false)
      }
      let idx = bitmap_index(bm, bit)
      let (child, removed) = node_remove(children[idx], hash, key, shift + 5)
      if !removed {
        return (node, false)
      }
      match child {
        Empty => {
          let next_bm = bm ^ bit
          if next_bm == 0U {
            (Empty, true)
          } else {
            let next_children = array_remove(children, idx)
            if next_children.length() == 1 {
              match next_children[0] {
                Leaf(_, _, _) | Collision(_, _) => (next_children[0], true)
                _ => (Bitmap(next_bm, next_children), true)
              }
            } else {
              (Bitmap(next_bm, next_children), true)
            }
          }
        }
        _ => (Bitmap(bm, array_replace(children, idx, child)), true)
      }
    }
  }
}

///|
fn[K, V] node_visit(node : HamtNode[K, V], visit : ((K, V)) -> Bool) -> Bool {
  match node {
    Empty => true
    Leaf(_, k, v) => visit((k, v))
    Collision(_, pairs) => {
      for p in pairs {
        if !visit(p) {
          return false
        }
      }
      true
    }
    Bitmap(_, children) => {
      for c in children {
        if !node_visit(c, visit) {
          return false
        }
      }
      true
    }
  }
}
