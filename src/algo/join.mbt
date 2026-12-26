///|
/// Merges two ascending runs into one ascending run, keeping equal elements in
/// the order they had in the inputs (all of `a` before `b`'s equal ones).
pub fn[T : Compare] merge(a : ArrayView[T], b : ArrayView[T]) -> Array[T] {
  let out : Array[T] = []
  let mut i = 0
  let mut j = 0
  let n = a.length()
  let m = b.length()
  while i < n && j < m {
    if a[i].compare(b[j]) <= 0 {
      out.push(a[i])
      i = i + 1
    } else {
      out.push(b[j])
      j = j + 1
    }
  }
  while i < n {
    out.push(a[i])
    i = i + 1
  }
  while j < m {
    out.push(b[j])
    j = j + 1
  }
  out
}

///|
/// Merges two ascending runs in place, leaving `b` unchanged and `a` holding
/// the merged result.
pub fn[T : Compare] merge_in_place(a : Array[T], b : Array[T]) -> Unit {
  let left = a.copy()
  a.clear()
  let mut i = 0
  let mut j = 0
  let n = left.length()
  let m = b.length()
  while i < n && j < m {
    if left[i].compare(b[j]) <= 0 {
      a.push(left[i])
      i = i + 1
    } else {
      a.push(b[j])
      j = j + 1
    }
  }
  while i < n {
    a.push(left[i])
    i = i + 1
  }
  while j < m {
    a.push(b[j])
    j = j + 1
  }
}

///|
fn[T] lower_bound_by(
  a : Array[T],
  lo : Int32,
  hi : Int32,
  val : T,
  cmp : (T, T) -> Int32,
) -> Int32 {
  let mut l = lo
  let mut r = hi
  while l < r {
    let m = l + (r - l) / 2
    if cmp(a[m], val) < 0 {
      l = m + 1
    } else {
      r = m
    }
  }
  l
}

///|
fn[T] upper_bound_by(
  a : Array[T],
  lo : Int32,
  hi : Int32,
  val : T,
  cmp : (T, T) -> Int32,
) -> Int32 {
  let mut l = lo
  let mut r = hi
  while l < r {
    let m = l + (r - l) / 2
    if cmp(a[m], val) <= 0 {
      l = m + 1
    } else {
      r = m
    }
  }
  l
}

///|
fn[T] sym_merge(
  a : Array[T],
  lo : Int32,
  mid : Int32,
  hi : Int32,
  cmp : (T, T) -> Int32,
) -> Unit {
  let len1 = mid - lo
  let len2 = hi - mid
  if len1 == 0 || len2 == 0 {
    return
  }
  if len1 + len2 == 2 {
    if cmp(a[mid], a[lo]) < 0 {
      a.swap(lo, mid)
    }
    return
  }
  let mut first_cut = lo
  let mut second_cut = mid
  if len1 > len2 {
    first_cut = lo + len1 / 2
    second_cut = lower_bound_by(a, mid, hi, a[first_cut], cmp)
  } else {
    second_cut = mid + len2 / 2
    first_cut = upper_bound_by(a, lo, mid, a[second_cut], cmp)
  }
  rotate_range(a, first_cut, mid, second_cut)
  let new_mid = first_cut + (second_cut - mid)
  sym_merge(a, lo, first_cut, new_mid, cmp)
  sym_merge(a, new_mid, second_cut, hi, cmp)
}

///|
/// Allocation-free stable merge of two adjacent sorted runs `a[0:mid]` and
/// `a[mid:len]` in place using rotation-based divide and conquer (`O(n log n)`
/// time, `O(1)` auxiliary heap allocation).
pub fn[T : Compare] in_place_merge(a : Array[T], mid~ : Int32) -> Unit {
  in_place_merge_by(a, mid~, cmp=fn(x, y) { x.compare(y) })
}

///|
/// Allocation-free stable merge of two adjacent runs sorted under `cmp`.
pub fn[T] in_place_merge_by(
  a : Array[T],
  mid~ : Int32,
  cmp~ : (T, T) -> Int32,
) -> Unit {
  let n = a.length()
  let m = if mid < 0 { 0 } else if mid > n { n } else { mid }
  sym_merge(a, 0, m, n, cmp)
}

///|
/// Merges `k` ascending runs into one ascending run with a heap of the runs'
/// current heads, in O(n log k). Equal elements are taken from the earlier run
/// first, so the merge is deterministic.
pub fn[T : Compare] k_way_merge(lists : ArrayView[ArrayView[T]]) -> Array[T] {
  let out : Array[T] = []
  let k = lists.length()
  if k == 0 {
    return out
  }
  let pos = Array::make(k, 0)
  let heap : Array[Int32] = []
  let mut i = 0
  while i < k {
    if lists[i].length() > 0 {
      heap.push(i)
    }
    i = i + 1
  }
  let cmp = fn(x : Int32, y : Int32) -> Int32 {
    let c = lists[x][pos[x]].compare(lists[y][pos[y]])
    if c != 0 {
      c
    } else {
      x.compare(y)
    }
  }
  let higher = fn(x : Int32, y : Int32) -> Int32 { cmp(y, x) }
  let mut h = heap.length() / 2 - 1
  while h >= 0 {
    sift_down_by(heap, h, heap.length(), higher)
    h = h - 1
  }
  while heap.length() > 0 {
    let li = heap[0]
    out.push(lists[li][pos[li]])
    pos[li] = pos[li] + 1
    if pos[li] >= lists[li].length() {
      let last = heap.pop().unwrap()
      if heap.length() > 0 {
        heap[0] = last
        sift_down_by(heap, 0, heap.length(), higher)
      }
    } else {
      sift_down_by(heap, 0, heap.length(), higher)
    }
  }
  out
}

///|
/// Running combination without an identity element: element `i` of the result
/// is `a[0] op a[1] op ... op a[i]`. The empty run yields an empty array.
pub fn[T] prefix_sum(a : ArrayView[T], op~ : (T, T) -> T) -> Array[T] {
  let out : Array[T] = []
  let n = a.length()
  if n == 0 {
    return out
  }
  let mut acc = a[0]
  out.push(acc)
  let mut i = 1
  while i < n {
    acc = op(acc, a[i])
    out.push(acc)
    i = i + 1
  }
  out
}

///|
/// Replaces every element but the first with the running combination up to it,
/// in place.
pub fn[T] scan_in_place(a : Array[T], op~ : (T, T) -> T) -> Unit {
  let n = a.length()
  let mut i = 1
  while i < n {
    a[i] = op(a[i - 1], a[i])
    i = i + 1
  }
}

///|
/// The first difference of adjacent elements: element 0 is kept, element `i`
/// is `op(a[i - 1], a[i])`. The empty run yields an empty array.
pub fn[T] adjacent_difference(a : ArrayView[T], op~ : (T, T) -> T) -> Array[T] {
  let out : Array[T] = []
  let n = a.length()
  if n == 0 {
    return out
  }
  out.push(a[0])
  let mut i = 1
  while i < n {
    out.push(op(a[i], a[i - 1]))
    i = i + 1
  }
  out
}

///|
/// The result of stepping two ordered runs side by side: an element of the
/// first run only, of the second only, or a pair of equal elements.
#derive(Eq, Debug)
pub(all) enum JoinEntry[A, B] {
  Left(A)
  Right(B)
  Both(A, B)
}

///|
pub extend JoinEntry with Eq::{equal, not_equal}

///|
pub extend JoinEntry with Debug::{to_repr}

///|
/// Walks two ordered runs together with an explicit comparator, yielding one
/// `JoinEntry` per step in the order the runs are consumed.
pub fn[A, B] merge_join_by(
  a : ArrayView[A],
  b : ArrayView[B],
  cmp~ : (A, B) -> Int32,
) -> Iter[JoinEntry[A, B]] {
  let mut i = 0
  let mut j = 0
  let n = a.length()
  let m = b.length()
  Iter::Iter(fn() {
    if i >= n && j >= m {
      return None
    }
    if i >= n {
      let entry = JoinEntry::Right(b[j])
      j = j + 1
      return Some(entry)
    }
    if j >= m {
      let entry = JoinEntry::Left(a[i])
      i = i + 1
      return Some(entry)
    }
    let c = cmp(a[i], b[j])
    if c < 0 {
      let entry = JoinEntry::Left(a[i])
      i = i + 1
      Some(entry)
    } else if c > 0 {
      let entry = JoinEntry::Right(b[j])
      j = j + 1
      Some(entry)
    } else {
      let entry = JoinEntry::Both(a[i], b[j])
      i = i + 1
      j = j + 1
      Some(entry)
    }
  })
}
