---
name: moonstl
description: Containers the MoonBit core library leaves out - an insertion-ordered map and set, a bijection, a counter, a range map, a trie, typed arenas and e-graphs, and the sequence algorithms and combinatoric generators that go with them. Use it when a program needs order plus hashing, a position for an entry, typed arena allocation, equality saturation, or a bisect/partition/permutation helper instead of writing one.
---

# moonstl

## Install

```
moon add moonbitstack/moonstl
```

```moonbit
import {
  "moonbitstack/moonstl/map",
  "moonbitstack/moonstl/egraph",
  "moonbitstack/moonstl/tree",
  "moonbitstack/moonstl/algo",
}
```

The module root re-exports the same types, so `import { "moonbitstack/moonstl" }`
is enough when you want several packages at once.

## Keep insertion order and still look up by key

`IndexMap` hashes the key and keeps the entries in a dense array, so a position
is an index and a lookup is a hash lookup.

```moonbit
fn recent(map : @map.IndexMap[String, Int32]) -> Array[String] {
  let _ = map.set("a", 1)
  let _ = map.set("b", 2)
  map.keys().to_array()
}
```

`remove` is `swap_remove`: the last entry takes the hole, in O(1). Use
`shift_remove` when the remaining positions must not move. `get_index(n)` reads
by position, `get_index_of(key)` reads a key's position.

For a ring of settings that a scope shadows, `ChainMap` reads through a stack and
writes only its first map; for counts, `Counter` drops a key when its count
reaches zero; for spans, `RangeMap` merges touching ranges that hold the same
value.

## Saturate an e-graph and extract minimal terms

```moonbit
fn simplify_div2() -> Bool raise {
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
  ignore(eg.saturate(rules[:]))
  eg.equiv(expr, x)
}
```

`EGraph` handles upward congruence closure through `union` + `rebuild` and
monotone cost-guided extraction through `extract`. For typed contiguous object
allocation, use `Arena[T]` and `ArenaId[T]` in `moonbitstack/moonstl/seq`.

## Search a sorted run without writing the loop

```moonbit
fn rank(scores : ArrayView[Int32]) -> Int32 {
  @algo.bisect_left(scores, 50)
}
```

`bisect_right` gives the other boundary and `equal_range` gives both. Runs that
have to change in place take an `Array` and say `_in_place`:
`nth_element_in_place`, `partial_sort_in_place`, `stable_partition_in_place`,
`next_permutation_in_place`. The generators (`Permutations`, `Combinations`,
`Powerset`, `Product`, `GrayCode`) are structs with `next()` and `iter()`.

`windows` walks a run in overlapping slices, `chunks` in disjoint ones; both are
lazy. `reservoir_sample` draws `k` elements from a stream of unknown length, each
equally likely, in one pass:

```moonbit
fn thin(readings : Iter[Int32]) -> Array[Int32] {
  @algo.reservoir_sample(readings, k=8, seed=42UL)
}
```

Pass `seed` whenever the draw has to repeat explicitly; without it the
deterministic default seed (`@spec.hash_seed()`) is used.

## Merge sets and keep a snapshot

`DisjointSet` numbers its elements, `DisjointSetMap` takes keys and interns them;
both `copy` into a structure that owns its arrays, so a copy merges on its own.

```moonbit
fn merge_pairs(count : Int32) -> (Int32, Int32) {
  let sets : @tree.DisjointSet = @tree.DisjointSet::new()
  for _ in 0..<count {
    let _ = sets.add()
  }
  let twin = sets.copy()
  for start in 0..<(count / 2) {
    let _ = twin.union(2 * start, 2 * start + 1)
  }
  (sets.set_count(), twin.set_count())
}
```

## Everything else in one line each

- `seq`: `RingBuffer` (ceiling, overwrite-or-refuse), `Arena`/`ArenaId`
  (typed append-only object pool), `SlotMap`/`DenseSlotMap`
  with generation-checked `SlotKey`s, `Slab` with plain indices, `SecondaryMap`,
  `GapBuffer`, `BitVec`/`BitSet` with word-level bitwise ops and `rank0/1`/`select0/1`, `SparseSet`, `LinkedList`
  with O(1) splice and split.
- `im`: `ImMap` / `ImSet` (32-way bitmap HAMT), `ImVec` (RRB-Vector with
  O(log N) `concat` and `slice`), and `TransientVec` batch builder.
- `map`: `IndexMap` (`entry` API for single-hash update), `MultiIndexTable`
  with atomic rollback across unique, multi-hash, and ordered secondary indices.
- `heap`: `DaryHeap`, `IndexHeap` (handles, `update`/`remove_at`), `PairingHeap`,
  `FibonacciHeap` (`decrease_key`), `MinMaxHeap`, `RadixHeap` (monotone keys).
- `tree`: `DisjointSet`, `DisjointSetMap`, `WeightedDisjointSet`, `RollbackDisjointSet`,
  `SegmentTree` (`last_where`), `LazySegmentTree`, `PersistentSegmentTree`, `TimeSegmentTree` +
  `offline_connectivity`, `SparseTable`, `LiChaoTree`, `Fenwick`, `IntervalTree`,
  `OrderStatisticTree`, `SkipList`, `Treap`, `ImplicitTreap` (split/merge/range-reverse), `ArenaTree`.
- `succinct`: `RsBitVec` (two-level superblock O(1) `rank0/1` & `select0/1`, <3.5% overhead),
  `EliasFano` (O(1) `get` & `next_ge`), `WaveletMatrix` (`range_kth`, `range_freq`, 2D count).
- `egraph`: `EGraph`, `Analysis` + `AnalyzedEGraph`, `CostFn` + DAG-aware
  `extract_dag`, and `Egglog` relational Datalog saturation with `explain_equiv`.
- `algo`: `bisect_*`, `nth_element_in_place`, allocation-free `in_place_merge`,
  `interval_schedule`, `fractional_knapsack`, `max_subarray`, `lis`, `lcs`,
  `knapsack_01`, `knapsack_unbounded`, `coin_change`, `mo_order` / `mo_solve`.
- `iter`: `Gen::make` / `Gen2` synchronous generators, `Peekable` / `MultiPeek`,
  `Permutations`, `Combinations`, `Powerset`, `GrayCode`, `pairwise`,
  `tuple_windows_3`, `tuple_windows_4`, `step_by`, `islice`, `kmerge_by`, `dedup_with_count`,
  `unfold`, `try_fold`, `filter_ok`, `flatten_ok`.
- `fn`: `memoize` / `memoize_lru`, `once_fn`, `compose` / `pipe2` / `pipe3`,
  `curry` / `flip`, `Trampoline`, `Transducer` over `@spec.StepFold` (`partitioning`,
  `windowing`, `enumerating`, `interposing`).
- `sketch`: `BloomFilter`, `CuckooFilter`, `CountMinSketch`, `HyperLogLog` (HLL++
  sparse/dense + empirical bias correction), `ThetaSketch`, `TDigest`, `Xor8`/`Xor16`,
  `BinaryFuse8`/`BinaryFuse16`, `DDSketch`, each with `encode`/`decode`.
- `text`: `Kmp`, `BoyerMoore`, `AhoCorasick` (dense DFA + leftmost-first/longest),
  `SuffixArray` (O(n) SA-IS + O(1) `lcp_query`), `SuffixAutomaton`, `FmIndex`
  (`bwt`/`ibwt`), `myers_distance`/`myers_search`/`myers_diff`, `SequenceMatcher`
  and the diff formats, B-tree `Rope` with UTF-16/char/UTF-8/line coordinates.
- `phf`: `PhfBuilder` (including CHD load-factor 1.0 `Minimal`) and the four tables
  with `#alias("_[_]")` indexing whose hash is computed at build time.
  `#phf.map`, `#phf.ordered_map`, `#phf.set` and `#phf.ordered_set` on a
  top-level `let` with a literal list generate `<name>_phf` through
  `moonx moonbitstack/moonstl/cmd/phfgen` as a dev_build rule; keys are literal
  `String`, `Int`, `Int64` or `UInt64`, values any expression.
- `laws`: Z3 `#proof_pure` container invariant theorems proved by `moon prove src/laws`.

## Rules worth knowing

- Bad input raises `@spec.Refused`: a capacity of zero, a rate outside `(0, 1)`,
  an overlapping range under `Overlap::Refuse`. A lookup that finds nothing
  returns `None`; an index out of range aborts as `Array` does.
- Hashed containers take `hash_seed`; by default it uses `@spec.hash_seed()`
  (deterministic across runs with zero entropy I/O). Pass an explicit seed if
  randomized bucket layout is required.
- Ordered containers take `Compare`, and most also a `_by` form that takes a
  comparator instead.
