///|
pub fn[T] Permutations::step_fold(
  self : Permutations[T],
  visit : (Array[T]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] Permutations::steps(
  self : Permutations[T],
) -> @spec.StepFold[Array[T]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] Combinations::step_fold(
  self : Combinations[T],
  visit : (Array[T]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] Combinations::steps(
  self : Combinations[T],
) -> @spec.StepFold[Array[T]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] CombinationsWithReplacement::step_fold(
  self : CombinationsWithReplacement[T],
  visit : (Array[T]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] CombinationsWithReplacement::steps(
  self : CombinationsWithReplacement[T],
) -> @spec.StepFold[Array[T]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] Product::step_fold(
  self : Product[T],
  visit : (Array[T]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] Product::steps(self : Product[T]) -> @spec.StepFold[Array[T]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] Powerset::step_fold(
  self : Powerset[T],
  visit : (Array[T]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] Powerset::steps(self : Powerset[T]) -> @spec.StepFold[Array[T]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn GrayCode::step_fold(
  self : GrayCode,
  visit : (Array[Bool]) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn GrayCode::steps(self : GrayCode) -> @spec.StepFold[Array[Bool]] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] Peekable::step_fold(self : Peekable[T], visit : (T) -> Bool) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] Peekable::steps(self : Peekable[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}

///|
pub fn[T] MultiPeek::step_fold(
  self : MultiPeek[T],
  visit : (T) -> Bool,
) -> Unit {
  @spec.StepFold::from_iter(self.iter()).step_fold(visit)
}

///|
pub fn[T] MultiPeek::steps(self : MultiPeek[T]) -> @spec.StepFold[T] {
  @spec.StepFold::make(fn(visit) { self.step_fold(visit) })
}
