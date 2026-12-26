///|
/// The one error type, so a caller can catch it without naming the package.
pub using @spec {
  type Refused,
  type StepResult,
  type StepFold,
  trait Foldable,
  trait Monoid,
  type Reducer,
  type Transducer,
}

///|
pub using @seq {
  type RingBuffer,
  type Overflow,
  type Slab,
  type SlotKey,
  type SlotMap,
  type DenseSlotMap,
  type SecondaryMap,
  type GapBuffer,
  type BitVec,
  type BitSet,
  type SparseSet,
  type LinkedList,
  type Arena,
  type ArenaId,
}

///|
pub using @im {type ImMap, type ImSet, type ImVec, type TransientVec}

///|
pub using @heap {
  type Order,
  type HeapKey,
  type DaryHeap,
  type IndexHeap,
  type PairingHeap,
  type FibonacciHeap,
  type MinMaxHeap,
  type RadixHeap,
}

///|
pub using @tree {
  type DisjointSet,
  type DisjointSetMap,
  type SegmentTree,
  type LazySegmentTree,
  type Fenwick,
  type IntervalTree,
  type IntervalKey,
  type OrderStatisticTree,
  type SkipList,
  type SkipListOptions,
  type Treap,
  type ImplicitTreap,
  type ArenaTree,
  type TreeId,
}

///|
pub using @succinct {type RsBitVec, type EliasFano, type WaveletMatrix}

///|
pub using @sketch {
  type BloomFilter,
  type BloomOptions,
  type Growth,
  type CuckooFilter,
  type CuckooOptions,
  type CountMinSketch,
  type HyperLogLog,
  type ThetaSketch,
  type TDigest,
  type Xor8,
  type Xor16,
  type BinaryFuse8,
  type BinaryFuse16,
  type DDSketch,
}

///|
pub using @phf {
  type PhfMap,
  type PhfSet,
  type PhfOrderedMap,
  type PhfOrderedSet,
  type PhfBuilder,
  type PhfBuild,
  type PhfOptions,
  type PhfLayout,
}

///|
pub using @text {
  type Kmp,
  type BoyerMoore,
  type AhoCorasick,
  type MatchKind,
  type SuffixArray,
  type SuffixAutomaton,
  type FmIndex,
  type EditOp,
  type SequenceMatcher,
  type SequenceMatcherOptions,
  type Match,
  type Opcode,
  type Rope,
  type RopeView,
  type RopeBuilder,
}

///|
pub using @map {
  type IndexMap,
  type IndexSet,
  type Entry,
  type OccupiedEntry,
  type VacantEntry,
  type MultiMap,
  type MultiSet,
  type SortedMultiMap,
  type SortedMultiSet,
  type BiMap,
  type Counter,
  type DefaultMap,
  type ChainMap,
  type FlatMap,
  type FlatSet,
  type FlatMultiMap,
  type FlatMultiSet,
  type RangeMap,
  type RangeSet,
  type Trie,
  type RadixTree,
  type Overlap,
  type MultiIndexTable,
  type UniqueIndex,
  type HashIndex,
  type OrderedIndex,
}

///|
pub using @egraph {
  type EClassId,
  type ENode,
  type RecExpr,
  type Pat,
  type Rewrite,
  type EGraph,
  type EGraphConfig,
  trait Analysis,
  type ConstData,
  type AnalyzedEGraph,
  trait CostFn,
  type Egglog,
  type Value,
  type Term,
  type Atom,
  type Action,
  type DatalogRule,
  type ExplainStep,
}

///|
pub using @iter {
  type Permutations,
  type Combinations,
  type CombinationsWithReplacement,
  type Product,
  type Powerset,
  type GrayCode,
  type Position,
  type Yielder,
  type Gen,
  type GenStep,
  type Gen2Ctx,
  type Gen2,
  type Peekable,
  type MultiPeek,
}

///|
pub using @fn {
  type MemoStats,
  type Memoized,
  type Trampoline,
  type Lens,
  type OptionalLens,
}

///|
pub using @algo {type JoinEntry}
