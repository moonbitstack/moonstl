///|
test "SparseTable matches brute-force min/max on all subranges" {
  let arr = [5, 2, 9, 1, 7, 3, 8, 4]
  let st = @tree.SparseTable::from_array(arr, op=(a, b) => {
    if a < b {
      a
    } else {
      b
    }
  })
  for l in 0..<arr.length() {
    for r in (l + 1)..<=arr.length() {
      let mut best = arr[l]
      for k in l..<r {
        if arr[k] < best {
          best = arr[k]
        }
      }
      assert_eq(st.query(l, r), Some(best))
    }
  }
  assert_eq(st.query(3, 3), None)
}

///|
test "PersistentSegmentTree supports versioned sums and k-th smallest" {
  let pst = @tree.PersistentSegmentTree::new(6)
  // Values [3, 1, 4, 1, 5, 2] mapped to positions 0..5
  let vals = [3, 1, 4, 1, 5, 2]
  let roots : Array[Int32] = [0]
  for v in vals {
    roots.push(pst.add(roots[roots.length() - 1], v, 1))
  }
  // Subarray [1, 5) = [1, 4, 1, 5] -> sorted [1, 1, 4, 5]
  assert_eq(pst.kth_smallest(roots[1], roots[5], 0), Some(1))
  assert_eq(pst.kth_smallest(roots[1], roots[5], 1), Some(1))
  assert_eq(pst.kth_smallest(roots[1], roots[5], 2), Some(4))
  assert_eq(pst.kth_smallest(roots[1], roots[5], 3), Some(5))
  assert_eq(pst.kth_smallest(roots[1], roots[5], 4), None)
  assert_eq(pst.range_sum(roots[3], 0, 4), 2) // [3, 1, 4] has two values < 4
}

///|
test "LiChaoTree matches brute-force line & segment minimum" {
  let lct = @tree.LiChaoTree::new(-10, 10)
  let lines = [(2.0, 3.0), (-1.5, 4.0), (0.5, -2.0)]
  for line in lines {
    lct.add_line(line.0, line.1)
  }
  lct.add_segment(-3, 2, 0.0, -5.0)
  for x in -10..<=10 {
    let mut best = lines[0].0 * x.to_double() + lines[0].1
    for line in lines {
      let y = line.0 * x.to_double() + line.1
      if y < best {
        best = y
      }
    }
    if x >= -3 && x <= 2 && -5.0 < best {
      best = -5.0
    }
    let got = lct.query(x).unwrap()
    assert_true((got - best).abs() < 1.0e-9)
  }
}
