# moonstl

Data structures and algorithms for MoonBit: the containers, e-graphs, and sequence
algorithms that the core library leaves out, in one module with one package per
family.

[Workbench](https://moonbitstack.github.io/moonstl) ·
[Guide](https://moonbitstack.github.io/moonstl/guide.html) ·
[Reference](https://moonbitstack.github.io/moonstl#reference) ·
[mooncakes](https://mooncakes.io/docs/moonbitstack/moonstl)

The showcase is a workbench of twenty-three structures running this module
compiled to WebAssembly, the ten package families, and an API reference
generated from the interfaces and the prose their declarations carry. The guide
walks the library one step at a time, and every snippet in it is compiled and
run before it is published.

```moonbit
///|
test {
  let map : @map.IndexMap[String, Int32] = @map.IndexMap::new()
  let _ = map.set("a", 1)
  let _ = map.set("b", 2)
  @test.assert_eq(map.get_index(1), Some(("b", 2)))
  @test.assert_eq(map.get_index_of("a"), Some(0))
}
```

## Packages

| Package | Carries |
|:--|:--|
| `spec` | `Refused`, the one error type; `hash_seed`, the deterministic default seed; `Foldable`, `StepFold`, `Transducer`, and `@moonknob` option resolution |
| `seq` | `RingBuffer`, `Arena`, `ArenaId`, `Slab`, `SlotMap`, `DenseSlotMap`, `SecondaryMap`, `GapBuffer`, `BitVec`, `BitSet`, `SparseSet`, `LinkedList` |
| `im` | `ImMap`, `ImSet` (32-way bitmap HAMT), `ImVec` (RRB-Vector with O(log N) `concat`/`slice`), `TransientVec` |
| `map` | `IndexMap` (with single-hash `Entry`), `IndexSet`, `MultiMap`, `SortedMultiMap`, `BiMap`, `Counter`, `DefaultMap`, `ChainMap`, `FlatMap`, `FlatSet`, `FlatMultiMap`, `FlatMultiSet`, `RangeMap`, `RangeSet`, `Trie`, `RadixTree`, `MultiIndexTable` |
| `heap` | `DaryHeap`, `IndexHeap`, `PairingHeap`, `FibonacciHeap`, `MinMaxHeap`, `RadixHeap` |
| `tree` | `DisjointSet`, `WeightedDisjointSet`, `RollbackDisjointSet`, `KindDisjointSet`, `TimeSegmentTree`, `DisjointSetMap`, `SegmentTree`, `LazySegmentTree`, `PersistentSegmentTree`, `LiChaoTree`, `SparseTable`, `Fenwick`, `IntervalTree`, `OrderStatisticTree`, `SkipList`, `Treap`, `ImplicitTreap`, `ArenaTree` |
| `succinct` | `RsBitVec` (two-level superblock O(1) `rank`/`select`), `EliasFano`, `WaveletMatrix` (`range_kth`, `range_freq`, 2D count) |
| `egraph` | `EGraph`, `EClassId`, `ENode`, `RecExpr`, `Pat`, `Rewrite`, `Analysis`, `AnalyzedEGraph`, `CostFn`, DAG-aware `extract_dag`, `Egglog` relational Datalog + `explain_equiv` |
| `sketch` | `BloomFilter`, `CuckooFilter`, `CountMinSketch`, `HyperLogLog` (HLL++ sparse/dense + bias correction), `ThetaSketch`, `TDigest`, `Xor8`, `Xor16`, `BinaryFuse8`, `BinaryFuse16`, `DDSketch` |
| `text` | `Kmp`, `BoyerMoore`, `AhoCorasick` (dense DFA + leftmost-first/longest), `SuffixArray` (O(n) SA-IS + O(1) `lcp_query`), `SuffixAutomaton`, `FmIndex` (`bwt`/`ibwt`), `myers_distance`/`myers_search`/`myers_diff`, `SequenceMatcher`, the diff formats, B-tree `Rope` |
| `phf` | `PhfMap`, `PhfSet`, `PhfOrderedMap`, `PhfOrderedSet`, `PhfBuilder` (with CHD load-factor 1.0 `Minimal` build) |
| `cmd/phfgen` | the generator behind `#phf.map` and its three siblings |
| `algo` | searching, selection, partitioning, allocation-free `in_place_merge`, greedy, dynamic programming (`lis`, `lcs`, `knapsack_01`), Mo's offline driver |
| `iter` | `Gen`/`Gen2` synchronous generators, `Peekable`, `MultiPeek`, combinatorics, `tuple_windows_4`, `kmerge_by` |
| `fn` | `Memoized`, `Trampoline`, `Lens`, `OptionalLens`, stateful `Transducer`s (`partitioning`, `windowing`, `enumerating`, `interposing`) |
| `laws` | Z3-verified `#proof_pure` container invariants proved via `moon prove src/laws` |

The module root re-exports the types of these packages, so one import is enough
to name them.

## Index maps: order and position

`IndexMap` keeps insertion order and gives every entry a position. A lookup is a
hash lookup; a position lookup is an array index.

```moonbit
///|
test {
  let map : @map.IndexMap[Int32, String] = @map.IndexMap::new()
  let _ = map.set(3, "three")
  let _ = map.set(1, "one")
  @test.assert_eq(map.keys().to_array(), [3, 1])
  map.sort_keys()
  @test.assert_eq(map.keys().to_array(), [1, 3])
  let _ = map.swap_remove(1)
  @test.assert_eq(map.to_array(), [(3, "three")])
}
```

`remove` is `swap_remove`: the last entry moves into the hole and the container
stays dense in O(1). A caller that needs the remaining positions to stay
contiguous calls `shift_remove`, which is O(n).

## E-graphs and arenas

`EGraph` stores equivalence classes of terms under congruence closure (`rebuild`)
and rewrites via equality saturation (`saturate`), then extracts a minimal-cost
`RecExpr` cleanly even when unions form cycles.

```moonbit
///|
test {
  let eg : @egraph.EGraph[String] = @egraph.EGraph::new()
  let x = eg.add(@egraph.ENode::leaf("x"))
  let two = eg.add(@egraph.ENode::leaf("2"))
  let mul = eg.add(@egraph.ENode::new("*", [x, two]))
  let expr = eg.add(@egraph.ENode::new("/", [mul, two]))
  let rules : Array[@egraph.Rewrite[String]] = [
    @egraph.Rewrite::new(
      "mul2",
      PApp("*", [PVar(0), PApp("2", [])]),
      PApp("<<", [PVar(0), PApp("1", [])]),
    ),
    @egraph.Rewrite::new(
      "cancel",
      PApp("/", [PApp("<<", [PVar(0), PApp("1", [])]), PApp("2", [])]),
      PVar(0),
    ),
  ]
  @test.assert_eq(eg.saturate(rules[:]), true)
  @test.assert_eq(eg.equiv(expr, x), true)
}
```

`seq.Arena` provides append-only typed indices `ArenaId[T]` with `alloc` and
`alloc_with` when objects are kept together in one slab without generation
overhead.

## Algorithms

Functions that leave the run alone take `ArrayView[T]`; functions that change it
take `Array[T]` and say so with `_in_place`; everything lazy takes and returns an
`Iter[T]`.

```moonbit
///|
test {
  let run : Array[Int32] = [5, 1, 4, 2]
  @test.assert_eq(@algo.bisect_left(@algo.sorted(run[:]), 4), 2)
  @algo.nth_element_in_place(run, 1)
  @test.assert_eq(run[1], 2)
  @test.assert_eq(@iter.chunks(run.iter(), 2).to_array().length(), 2)
}
```

The combinatoric generators are structs with `next()` and `iter()`, and they
enumerate in the order Python's `itertools` produces, so a reader can check one
against the other.

Windows walk a run in overlapping slices; `chunks` walks it in disjoint ones.
Both are lazy, so a long run is read one window at a time.

```moonbit
///|
test {
  let run : Array[Int32] = [1, 2, 3, 4]
  @test.assert_eq(@iter.windows(run[:], 2).to_array(), [[1, 2], [2, 3], [3, 4]])
}
```

`reservoir_sample` draws `k` elements from a stream whose length is not known in
advance, in one pass, with every element equally likely to be among them. The
draw is a function of the stream and the seed, so a fixed seed replays the same
sample; without one the process-wide seed is used.

```moonbit
///|
test {
  let readings : Array[Int32] = [4, 8, 15, 16, 23, 42]
  let drawn = @algo.reservoir_sample(readings[:].iter(), k=2, seed=5UL)
  @test.assert_eq(drawn.length(), 2)
  @test.assert_eq(
    drawn,
    @algo.reservoir_sample(readings[:].iter(), k=2, seed=5UL),
  )
}
```


```moonbit
///|
test {
  let pairs : @iter.Permutations[Int32] = @iter.Permutations::new([1, 2, 3], length=2)
  @test.assert_eq(pairs.iter().to_array(), [
    [1, 2], [1, 3], [2, 1], [2, 3], [3, 1], [3, 2],
  ])
}
```

## Generators, transducers and higher-order combinators

`iter` provides zero-thread synchronous `Gen::make` / `Gen2` generators backed by
MoonBit's `%async.suspend` intrinsics alongside `Peekable`, `pairwise`, and
`kmerge_by`. `fn` provides `memoize_lru`, `Trampoline`, and zero-allocation
single-pass `Transducer`s over `@spec.StepFold`.

```moonbit
///|
test {
  let evens = @iter.Gen::make(async fn(y) {
    let mut i : Int32 = 0
    while i < 6 {
      if i % 2 == 0 {
        y.yield_(i)
      }
      i = i + 1
    }
  })
  let xf = @fn.mapping(fn(x : Int32) { x * 10 }).and_then(@fn.taking(2))
  @test.assert_eq(@fn.transduce_iter_array(evens, xf), [0, 20])
}
```

## Handles, heaps and trees

A `SlotMap` hands out `SlotKey`s that carry the generation of the slot they were
issued for, so a key to a removed entry reads as absent instead of reaching the
next occupant; a `Slab` hands out plain indices and makes the opposite trade.

```moonbit
///|
test {
  let slots : @seq.SlotMap[String] = @seq.SlotMap::new()
  let first = slots.insert("a")
  let _ = slots.remove(first)
  let _ = slots.insert("b")
  @test.assert_eq(slots.get(first), None)
  @test.assert_eq(slots.length(), 1)
}
```

The heaps cover the two shapes an array can take and the two that need nodes: a
d-ary heap and an index heap where every entry carries a handle, then a pairing
heap and a Fibonacci heap whose `decrease_key` costs nothing to undo. `MinMaxHeap`
answers from both ends and `RadixHeap` refuses a key below the last one popped
rather than reordering.

```moonbit
///|
test {
  let heap : @heap.IndexHeap[Int32] = @heap.IndexHeap::new()
  let handle = heap.insert(9)
  let _ = heap.insert(4)
  let _ = heap.update(handle, 1)
  @test.assert_eq(heap.pop(), Some(1))
}
```

The trees are the range structures an index needs: a segment tree combines an
associative operation over a range, a lazy one takes a range update, a Fenwick
tree keeps prefix sums that grow at a point, and an interval tree answers which
spans cover a point. `OrderStatisticTree` and `SkipList` answer by position as
well as by key.

```moonbit
///|
test {
  let tree : @tree.SegmentTree[Int32] = @tree.SegmentTree::from_array(
    [3, 1, 4, 1, 5], op=(a : Int32, b : Int32) => a + b, identity=0,
  )
  @test.assert_eq(tree.query(1, 4), 6)
}
```

A `DisjointSet` starts with every element alone: `union` joins the sets of two
elements and `connected` answers whether two are already in one. `copy` takes
the whole structure with it, so a copy merges further while the original stays
where it was.

```moonbit
///|
test {
  let sets : @tree.DisjointSet = @tree.DisjointSet::new()
  for _ in 0..<4 {
    let _ = sets.add()
  }
  let _ = sets.union(0, 1)
  let twin = sets.copy()
  let _ = twin.union(2, 3)
  @test.assert_eq(twin.set_count(), 2)
  @test.assert_eq(sets.set_count(), 3)
  @test.assert_eq(sets.component_size(3), 1)
}
```

`DisjointSetMap` does the same for keys of any type: a key is interned to an
index the first time it is seen, so `union`, `connected` and `find` take the
keys themselves and the indices stay out of sight.

## Sketches, strings and perfect hashes

When an exact answer costs more than it is worth, the sketch package trades
accuracy for a fixed amount of memory: a Bloom filter with no false negatives, a
Count-Min that never under-estimates, a HyperLogLog for a distinct count, and a
t-digest for quantiles. Each round-trips through its own byte format.

```moonbit
///|
test {
  let log : @sketch.HyperLogLog[Int32] = @sketch.HyperLogLog::new(precision=12)
  for i in 0..<1000 {
    log.add(i)
  }
  let estimate = log.estimate()
  @test.assert_eq(estimate > 900.0 && estimate < 1100.0, true)
}
```

`text` answers the string questions a matcher asks — one pattern, many patterns,
every occurrence, the longest repeated substring — and `SequenceMatcher` follows
the algorithm Python's `difflib` uses, so the diffs line up with the ones Python
prints.

```moonbit
///|
test {
  let automaton : @text.SuffixAutomaton = @text.SuffixAutomaton::new("banana")
  @test.assert_eq(automaton.count_occurrences("ana"), 2)
}
```

A `phf` table hashes its keys once, while it is built, so a lookup is a single
comparison; the layout is a plain value, which is what lets a generated module
carry one as a literal.

`#phf.map`, `#phf.ordered_map`, `#phf.set` and `#phf.ordered_set` go on a
top-level `let` holding a written-out list. The generator lays the table out
while the program is built; the list stays as it is and the table reads it.

<!-- nocheck -->
```moonbit
#phf.ordered_map
let keywords : Array[(String, Token)] = [("fn", Fn), ("let", Let), ("match", Match)]

fn token(word : String) -> Token? {
  keywords_phf.get(word)
}
```

The keys are literal `String`, `Int`, `Int64` or `UInt64` values; the values are
any expressions. The table is `keywords_phf`, public when the list is.
`name="..."` renames it, and `build="search"`, `"quick"` or `"minimal"` with
`seed="N"` set the layout as `PhfOptions` does. A list changed without running
the generator again either still fits its layout or stops the program at start-up
with the reason; `--check` catches it in CI.

The generator wires in as a dev_build rule, in `moon.mod`:

<!-- nocheck -->
```
rule(name: "phf", command: "moonx moonbitstack/moonstl/cmd/phfgen -C \"$mod_dir\" \"$input\" -o \"$output\"")
```

and in the `moon.pkg` of the package, which imports `moonbitstack/moonstl/phf`:

<!-- nocheck -->
```
dev_build(rule: "phf", input: "keywords.mbt", output: "keywords.g.mbt")
formatter(ignore: [ "keywords.g.mbt" ])
```

`src/examples/keywords` is a working copy of both files.

## Names, order and failure

Method names follow the core library: `new`, `from_array`, `from_iter`, `length`,
`is_empty`, `clear`, `copy`, `iter`, `get` returning `Option`, `at` aborting.

Ordered containers take `Compare` and also a `_by` form that takes a comparator;
hashed containers take `Hash + Eq` and a `hash_seed`. By default `hash_seed` uses
the deterministic constant `@spec.hash_seed()`; pass an explicit `hash_seed`
derived from input or entropy when a run must randomize bucket order.

Input that cannot be used is refused with one type, `Refused`: a capacity of
zero, a rate outside `(0, 1)`, a branching factor below 2, two sketches of
different shape asked to combine, a range inserted where the overlap policy
forbids it. A lookup that finds nothing returns `None` instead, and an
out-of-range index aborts as `Array` does.

```moonbit
///|
test {
  let built : Result[Unit, Int32] = try {
    let ring : @seq.RingBuffer[Int32] = @seq.RingBuffer::new(capacity=0)
    let _ = ring
    Ok(())
  } catch {
    @spec.Refused::Capacity(got~) => Err(got)
    _ => Err(-1)
  }
  @test.assert_eq(built, Err(0))
}
```

## Conformance

The behaviour of the structures is pinned to the result two independent
reference implementations produce for the same inputs. The values are computed
once and replayed, so a change that drifts from the reference fails the suite
rather than passing quietly. Probabilistic structures are held to the bound
their construction promises instead of to one implementation's bits.

| Package | What the reference pins |
|:--|:--|
| `seq` | ring-buffer overwrite, bit-vector rank and select, gap-buffer edits, list splices |
| `map` | counter counts and `most_common`, flat-set order and index, index-map positions, range-set gaps |
| `heap` | pop order of the d-ary, pairing and fibonacci heaps, min-max alternation, radix pop order |
| `tree` | fenwick and segment range sums, disjoint-set components, treap in-order |
| `sketch` | count-min within its error, hyperloglog within three standard errors, t-digest near the true quantile, bloom free of false negatives |
| `text` | kmp and aho-corasick occurrences, the z-function, suffix order, the matcher ratio |
| `phf` | the map answers its key set, the ordered map gives each key its index |
| `algo` | bisect on every probe, the generators in enumeration order, selection, merge, prefix and rotate, window slicing, the seeded draw |

Every check passes. The vectors and the two generators that agree on them live
in `scripts/`. A draw is pinned twice over: a fixed seed has to reproduce the
same sample in both reference implementations, and the library's own test holds
the draw to its uniformity — over 4000 seeds every element lands in the sample
within the binomial spread of `k / n`.

## Checks

```
moon check --target all --deny-warn
moon build --target all
moon test --target all
```

## Conformance

`scripts/verify_formal.py` proves e-graph congruence closure and monotone cost relaxation via Z3 SMT, and `scripts/diff_python.py` cross-checks `itertools`/`functools` (`pairwise`/`islice`/`compress`/`kmerge`/`lru_cache`) in the `conformance` CI job (`scripts/check_vector_agreement.sh` verifies Python/Rust vector parity locally).

## Licence

Apache-2.0.
