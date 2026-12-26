///|
/// Early-exit push traversal over `RingBuffer`.
pub fn[T] RingBuffer::step_fold(
  self : RingBuffer[T],
  visit : (T) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view of `RingBuffer`.
pub fn[T] RingBuffer::steps(self : RingBuffer[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `Slab`.
pub fn[T] Slab::step_fold(self : Slab[T], visit : (T) -> Bool) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view of `Slab`.
pub fn[T] Slab::steps(self : Slab[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `SlotMap`.
pub fn[T] SlotMap::step_fold(self : SlotMap[T], visit : (T) -> Bool) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view of `SlotMap`.
pub fn[T] SlotMap::steps(self : SlotMap[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `DenseSlotMap`.
pub fn[T] DenseSlotMap::step_fold(
  self : DenseSlotMap[T],
  visit : (T) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view of `DenseSlotMap`.
pub fn[T] DenseSlotMap::steps(self : DenseSlotMap[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `GapBuffer`.
pub fn[T] GapBuffer::step_fold(
  self : GapBuffer[T],
  visit : (T) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view of `GapBuffer`.
pub fn[T] GapBuffer::steps(self : GapBuffer[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `BitVec`.
pub fn BitVec::step_fold(self : BitVec, visit : (Bool) -> Bool) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[Bool]` view of `BitVec`.
pub fn BitVec::steps(self : BitVec) -> @spec.StepFold[Bool] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `BitSet`.
pub fn BitSet::step_fold(self : BitSet, visit : (Int32) -> Bool) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[Int32]` view of `BitSet`.
pub fn BitSet::steps(self : BitSet) -> @spec.StepFold[Int32] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `SparseSet`.
pub fn[T] SparseSet::step_fold(
  self : SparseSet[T],
  visit : (T) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view of `SparseSet`.
pub fn[T] SparseSet::steps(self : SparseSet[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `LinkedList`.
pub fn[T] LinkedList::step_fold(
  self : LinkedList[T],
  visit : (T) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view of `LinkedList`.
pub fn[T] LinkedList::steps(self : LinkedList[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
/// Early-exit push traversal over `Arena`.
pub fn[T] Arena::step_fold(self : Arena[T], visit : (T) -> Bool) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
/// Returns a `@spec.StepFold[T]` view of `Arena`.
pub fn[T] Arena::steps(self : Arena[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub impl[T] @spec.Foldable for RingBuffer[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[T] @spec.Foldable for Slab[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[T] @spec.Foldable for SlotMap[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[T] @spec.Foldable for DenseSlotMap[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[T] @spec.Foldable for GapBuffer[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl @spec.Foldable for BitVec with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl @spec.Foldable for BitSet with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[T] @spec.Foldable for SparseSet[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[T] @spec.Foldable for LinkedList[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}

///|
pub impl[T] @spec.Foldable for Arena[T] with fn step_drive(self, visit) {
  self.step_fold(fn(_) { visit() })
}
