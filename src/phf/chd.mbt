///|
/// The build parameters of a layout kind. `bucket_div` keys share a bucket on
/// average; the load ratio determines the table size; `max_displacement` bounds
/// the per-bucket search before the builder moves on to another salt.
priv struct BuildParams {
  bucket_div : Int32
  load_den : Int32
  load_num : Int32
  max_displacement : Int32
}

///|
fn build_params(build : PhfBuild) -> BuildParams {
  match build {
    Search =>
      { bucket_div: 4, load_den: 10, load_num: 9, max_displacement: 65536, }
    Quick => { bucket_div: 4, load_den: 2, load_num: 1, max_displacement: 8, }
    Minimal =>
      { bucket_div: 4, load_den: 1, load_num: 1, max_displacement: 65536, }
  }
}

///|
/// The number of buckets. A bucket is placed as a run of consecutive slots, so
/// four keys per bucket keeps the displacement search short without making the
/// displacement table itself large.
fn bucket_count(n : Int32, params : BuildParams) -> Int32 {
  let count = n / params.bucket_div
  if count < 1 {
    1
  } else {
    count
  }
}

///|
/// The smallest table that holds `n` keys at the given load, never below eight
/// slots so that tiny key sets still have room for a bucket.
fn table_len_for(n : Int32, params : BuildParams) -> Int32 {
  let numerator = n.to_int64().reinterpret_as_uint64() *
    params.load_den.to_int64().reinterpret_as_uint64()
  let denominator = params.load_num.to_int64().reinterpret_as_uint64()
  let scaled = (numerator + denominator - 1) / denominator
  if scaled < 8 {
    8
  } else {
    scaled.to_int()
  }
}

///|
/// CHD per-bucket hash slot for `Minimal` (load factor 1.0): negative
/// displacements directly encode a singleton bucket's assigned free slot as
/// `-(slot + 1)`, while non-negative displacements mix `hash` with a bucket
/// seed.
fn phf_chd_slot(
  hash : UInt64,
  displacement : Int32,
  table_len : Int32,
) -> Int32 {
  if displacement < 0 {
    -displacement - 1
  } else {
    let seed = displacement.to_int64().reinterpret_as_uint64()
    let mixed = phf_mix64(hash ^ (seed * 0x9e3779b97f4a7c15UL))
    (mixed % table_len.to_int64().reinterpret_as_uint64()).to_int()
  }
}

///|
/// The slot a key lands in, given its hash and the bucket's displacement.
fn slot_for(layout : PhfLayout, hash : UInt64, bucket : Int32) -> Int32 {
  let d = layout.disps[bucket]
  match layout.build {
    Minimal => phf_chd_slot(hash, d, layout.table_len)
    _ => phf_slot(hash, d, layout.table_len)
  }
}

///|
/// Whether a bucket can never be placed: two keys with low hashes equal modulo
/// the table length collide for every displacement. Detecting that saves a full
/// sweep of displacements before giving up on the salt.
fn bucket_is_impossible(
  hashes : FixedArray[UInt64],
  items : FixedArray[Int32],
  start : Int32,
  count : Int32,
  table_len : Int32,
) -> Bool {
  let modulus = table_len.to_int64().reinterpret_as_uint64()
  for i in 0..<count {
    let a = (hashes[items[start + i]] & 0xFFFFFFFF) % modulus
    for j in 0..<i {
      if (hashes[items[start + j]] & 0xFFFFFFFF) % modulus == a {
        return true
      }
    }
  }
  false
}

///|
/// Groups keys into buckets and returns `(counts, starts, items, order)` where
/// `order` sorts buckets by descending size.
fn group_buckets(
  hashes : FixedArray[UInt64],
  buckets : Int32,
) -> (FixedArray[Int32], FixedArray[Int32], FixedArray[Int32], Array[Int32]) {
  let n = hashes.length()
  let counts : FixedArray[Int32] = FixedArray::make(buckets, 0)
  let bucket_of : FixedArray[Int32] = FixedArray::make(n, 0)
  for i in 0..<n {
    let bucket = phf_bucket(hashes[i], buckets)
    bucket_of[i] = bucket
    counts[bucket] = counts[bucket] + 1
  }
  let starts : FixedArray[Int32] = FixedArray::make(buckets, 0)
  let mut running = 0
  for b in 0..<buckets {
    starts[b] = running
    running = running + counts[b]
  }
  let items : FixedArray[Int32] = FixedArray::make(n, 0)
  let cursor : FixedArray[Int32] = FixedArray::make(buckets, 0)
  for b in 0..<buckets {
    cursor[b] = starts[b]
  }
  for i in 0..<n {
    let bucket = bucket_of[i]
    items[cursor[bucket]] = i
    cursor[bucket] = cursor[bucket] + 1
  }
  let order : Array[Int32] = Array(capacity=buckets)
  for b in 0..<buckets {
    order.push(b)
  }
  order.sort_by(fn(a, b) {
    let left = counts[a]
    let right = counts[b]
    if left > right {
      -1
    } else if left < right {
      1
    } else {
      a - b
    }
  })
  (counts, starts, items, order)
}

///|
/// Places every bucket, largest first, at the smallest displacement that keeps
/// the bucket's slots free and distinct. Returns the displacement of each bucket,
/// or `None` when this salt cannot place the key set.
fn place_buckets(
  hashes : FixedArray[UInt64],
  buckets : Int32,
  table_len : Int32,
  max_displacement : Int32,
) -> Array[Int32]? {
  let (counts, starts, items, order) = group_buckets(hashes, buckets)
  let owner : FixedArray[Int32] = FixedArray::make(table_len, -1)
  let disps : Array[Int32] = Array::make(buckets, 0)
  for position in 0..<buckets {
    let bucket = order[position]
    let count = counts[bucket]
    if count > 0 {
      if bucket_is_impossible(hashes, items, starts[bucket], count, table_len) {
        return None
      }
      let slots : FixedArray[Int32] = FixedArray::make(count, 0)
      let mut chosen = -1
      let mut displacement = 0
      while chosen < 0 && displacement < max_displacement {
        let mut fits = true
        let mut j = 0
        while fits && j < count {
          let slot = phf_slot(
            hashes[items[starts[bucket] + j]],
            displacement,
            table_len,
          )
          if owner[slot] >= 0 {
            fits = false
          } else {
            let mut t = 0
            while fits && t < j {
              if slots[t] == slot {
                fits = false
              }
              t = t + 1
            }
            if fits {
              slots[j] = slot
            }
          }
          j = j + 1
        }
        if fits {
          chosen = displacement
        }
        displacement = displacement + 1
      }
      if chosen < 0 {
        return None
      }
      for j in 0..<count {
        owner[slots[j]] = items[starts[bucket] + j]
      }
      disps[bucket] = chosen
    }
  }
  Some(disps)
}

///|
/// Bucketed CHD minimal perfect hashing with exact load factor `1.0`
/// (`table_len == n`). Multi-key buckets find a collision-free seed `d >= 0`
/// first; singleton buckets are assigned directly to remaining free slots as
/// `-(slot + 1)` in O(1) without searching.
fn place_chd_minimal(
  hashes : FixedArray[UInt64],
  buckets : Int32,
  n : Int32,
  max_displacement : Int32,
) -> Array[Int32]? {
  let (counts, starts, items, order) = group_buckets(hashes, buckets)
  let owner : FixedArray[Int32] = FixedArray::make(n, -1)
  let disps : Array[Int32] = Array::make(buckets, 0)
  let mut single_pos = buckets
  for position in 0..<buckets {
    let bucket = order[position]
    let count = counts[bucket]
    if count <= 1 {
      single_pos = position
      break
    }
    let slots : FixedArray[Int32] = FixedArray::make(count, 0)
    let mut chosen = -1
    let mut d = 0
    while chosen < 0 && d < max_displacement {
      let mut fits = true
      let mut j = 0
      while fits && j < count {
        let slot = phf_chd_slot(hashes[items[starts[bucket] + j]], d, n)
        if owner[slot] >= 0 {
          fits = false
        } else {
          let mut t = 0
          while fits && t < j {
            if slots[t] == slot {
              fits = false
            }
            t = t + 1
          }
          if fits {
            slots[j] = slot
          }
        }
        j = j + 1
      }
      if fits {
        chosen = d
      }
      d = d + 1
    }
    if chosen < 0 {
      return None
    }
    for j in 0..<count {
      owner[slots[j]] = items[starts[bucket] + j]
    }
    disps[bucket] = chosen
  }
  // Collect free slots and assign singleton buckets in O(1).
  let free : Array[Int32] = []
  for s in 0..<n {
    if owner[s] < 0 {
      free.push(s)
    }
  }
  let mut free_cursor = 0
  for position in single_pos..<buckets {
    let bucket = order[position]
    if counts[bucket] == 1 {
      let slot = free[free_cursor]
      free_cursor = free_cursor + 1
      owner[slot] = items[starts[bucket]]
      disps[bucket] = -(slot + 1)
    }
  }
  Some(disps)
}

///|
/// Builds a layout for pre-computed key bytes.
///
/// The search is bounded twice over: each bucket tries at most
/// `max_displacement` displacements, and a salt that cannot place every bucket
/// is replaced by the next one. When every salt has failed the table doubles and
/// the search starts again, because a lower load factor makes a placement easier
/// to find. `None` means the bounds were exhausted.
fn search_layout(
  bytes : Array[Bytes],
  build : PhfBuild,
  seed : Int32,
) -> PhfLayout? {
  let n = bytes.length()
  let params = build_params(build)
  if n == 0 {
    return Some({
      build,
      salt: phf_salt(seed, 0),
      buckets: 1,
      table_len: 1,
      length: 0,
      disps: [0],
    })
  }
  match build {
    Minimal => {
      // Exact minimal perfect hash: table_len == n (load factor 1.0).
      let buckets = if n <= 4 { 1 } else { (n + 2) / 3 }
      let mut attempt = 0
      while attempt < 128 {
        let salt = phf_salt(seed, attempt)
        let hashes : FixedArray[UInt64] = FixedArray::make(n, 0)
        for i in 0..<n {
          hashes[i] = phf_hash(bytes[i][:], salt)
        }
        match place_chd_minimal(hashes, buckets, n, params.max_displacement) {
          Some(disps) =>
            return Some({
              build,
              salt,
              buckets,
              table_len: n,
              length: n,
              disps,
            })
          None => attempt = attempt + 1
        }
      }
      None
    }
    _ => {
      let buckets = bucket_count(n, params)
      let mut table_len = table_len_for(n, params)
      let mut grow = 0
      while grow < 6 {
        let mut attempt = 0
        while attempt < 64 {
          let salt = phf_salt(seed, grow * 64 + attempt)
          let hashes : FixedArray[UInt64] = FixedArray::make(n, 0)
          for i in 0..<n {
            hashes[i] = phf_hash(bytes[i][:], salt)
          }
          match
            place_buckets(hashes, buckets, table_len, params.max_displacement) {
            Some(disps) =>
              return Some({ build, salt, buckets, table_len, length: n, disps, })
            None => attempt = attempt + 1
          }
        }
        if table_len > 0x10000000 {
          break
        }
        table_len = table_len * 2
        grow = grow + 1
      }
      None
    }
  }
}
