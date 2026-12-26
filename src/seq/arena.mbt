///|
/// A typed index handle into an [`Arena`]. The phantom type parameter `T` keeps
/// handles from one element type separate from handles of another without runtime
/// overhead.
#warnings("-unused_type_variable")
#derive(Eq, Compare, Hash, Debug)
pub(all) struct ArenaId[T] {
  index : Int32
}

///|
pub extend ArenaId with Eq::{equal, not_equal}

///|
pub extend ArenaId with Compare::{compare, lt, le, gt, ge}

///|
pub extend ArenaId with Hash::{hash, hash_combine}

///|
pub extend ArenaId with Debug::{to_repr}

///|
pub impl[T] Show for ArenaId[T] with fn output(self, logger) {
  logger.write_string("ArenaId(\{self.index})")
}

///|
pub extend ArenaId with Show::{to_string, output}

///|
pub impl[T] ToJson for ArenaId[T] with fn to_json(self) {
  Json::number(self.index.to_double())
}

///|
pub extend ArenaId with ToJson::{to_json}

///|
pub impl[T] FromJson for ArenaId[T] with fn from_json(json, path) {
  let index : Int32 = FromJson::from_json(json, path)
  if index < 0 {
    raise JsonDecodeError((path, "ArenaId: negative index"))
  }
  { index, }
}

///|
pub extend ArenaId with FromJson::{from_json}

///|
/// Zero-based position of this element inside its owning [`Arena`].
pub fn[T] ArenaId::index(self : ArenaId[T]) -> Int32 {
  self.index
}

///|
/// Reconstructs an [`ArenaId`] from a non-negative integer index, refusing
/// negative indices with `Refused::Capacity`.
pub fn[T] ArenaId::from_index(index : Int32) -> ArenaId[T] raise @spec.Refused {
  if index < 0 {
    raise @spec.Refused::Capacity(got=index)
  }
  { index, }
}

///|
/// An append-only contiguous object pool addressed by [`ArenaId`]. Entries
/// live in one dense array and never move once allocated, making `Arena` ideal
/// for graphs, ASTs, IR nodes, and ECS chunks where deletion happens in bulk via
/// [`clear`].
///
/// ```mbt check
/// test {
///   let arena : @seq.Arena[String] = @seq.Arena::new()
///   let a = arena.alloc("head")
///   let b = arena.alloc("tail")
///   @test.assert_eq(arena.get(a), Some("head"))
///   @test.assert_eq(arena.at(b), "tail")
///   @test.assert_eq(arena.length(), 2)
/// }
/// ```
#derive(Eq, Debug)
pub struct Arena[T] {
  values : Array[T]
}

///|
/// An empty arena with space reserved for `capacity` entries (`capacity < 0`
/// is treated as `0`).
pub fn[T] Arena::new(capacity~ : Int32 = 0) -> Arena[T] {
  let values : Array[T] = []
  if capacity > 0 {
    values.reserve_capacity(capacity)
  }
  { values, }
}

///|
/// Allocates every element of `values` in order into a new arena.
pub fn[T] Arena::from_array(values : ArrayView[T]) -> Arena[T] {
  let out : Array[T] = []
  out.reserve_capacity(values.length())
  for v in values {
    out.push(v)
  }
  { values: out, }
}

///|
/// Allocates every element produced by `values` into a new arena.
pub fn[T] Arena::from_iter(values : Iter[T]) -> Arena[T] {
  let out : Array[T] = []
  for v in values {
    out.push(v)
  }
  { values: out, }
}

///|
/// Appends `value` to the arena and returns its typed handle.
pub fn[T] Arena::alloc(self : Arena[T], value : T) -> ArenaId[T] {
  let index = self.values.length()
  self.values.push(value)
  { index, }
}

///|
/// Allocates one slot initialized by `make(id)`, allowing self-referential
/// structures to store their own handle at construction time.
pub fn[T] Arena::alloc_with(
  self : Arena[T],
  make : (ArenaId[T]) -> T,
) -> ArenaId[T] {
  let index = self.values.length()
  let id : ArenaId[T] = { index, }
  let value = make(id)
  if self.values.length() != index {
    abort("moonstl: Arena::alloc_with re-entered arena")
  }
  self.values.push(value)
  id
}

///|
/// The element stored at `id`, or `None` when out of bounds.
pub fn[T] Arena::get(self : Arena[T], id : ArenaId[T]) -> T? {
  if id.index < 0 || id.index >= self.values.length() {
    None
  } else {
    Some(self.values[id.index])
  }
}

///|
/// The element stored at `id`; aborts when out of bounds.
#callsite(autofill(loc))
pub fn[T] Arena::at(self : Arena[T], id : ArenaId[T], loc~ : SourceLoc) -> T {
  match self.get(id) {
    Some(value) => value
    None => abort("\{loc}: moonstl: ArenaId out of bounds")
  }
}

///|
/// Indexing operator alias for `Arena::at`.
#alias("_[_]")
pub fn[T] Arena::index(self : Arena[T], id : ArenaId[T]) -> T {
  self.at(id)
}

///|
/// Overwrites the element at `id`, returning whether `id` exists in this arena.
pub fn[T] Arena::set(self : Arena[T], id : ArenaId[T], value : T) -> Bool {
  if id.index < 0 || id.index >= self.values.length() {
    false
  } else {
    self.values[id.index] = value
    true
  }
}

///|
/// Overwrites the element at `id`; aborts when out of bounds.
#callsite(autofill(loc))
pub fn[T] Arena::set_at(
  self : Arena[T],
  id : ArenaId[T],
  value : T,
  loc~ : SourceLoc,
) -> Unit {
  if !self.set(id, value) {
    abort("\{loc}: moonstl: ArenaId out of bounds")
  }
}

///|
/// Indexed assignment operator alias for `Arena::set_at`.
#alias("_[_]=_")
pub fn[T] Arena::set_index(self : Arena[T], id : ArenaId[T], value : T) -> Unit {
  self.set_at(id, value)
}

///|
/// Whether `id` names a valid slot in this arena.
pub fn[T] Arena::contains(self : Arena[T], id : ArenaId[T]) -> Bool {
  id.index >= 0 && id.index < self.values.length()
}

///|
/// How many elements have been allocated in this arena.
pub fn[T] Arena::length(self : Arena[T]) -> Int32 {
  self.values.length()
}

///|
/// Whether the arena holds no elements.
pub fn[T] Arena::is_empty(self : Arena[T]) -> Bool {
  self.values.is_empty()
}

///|
/// Drops all allocated elements, keeping capacity for reuse.
pub fn[T] Arena::clear(self : Arena[T]) -> Unit {
  self.values.clear()
}

///|
/// Returns a shallow independent copy sharing the same handle positions.
pub fn[T] Arena::copy(self : Arena[T]) -> Arena[T] {
  { values: self.values.copy(), }
}

///|
/// Iterates every valid handle in allocation order.
pub fn[T] Arena::ids(self : Arena[T]) -> Iter[ArenaId[T]] {
  let mut cursor = 0
  Iter::Iter(() => {
    if cursor < self.values.length() {
      let id : ArenaId[T] = { index: cursor, }
      cursor = cursor + 1
      Some(id)
    } else {
      None
    }
  })
}

///|
/// Iterates every element in allocation order.
pub fn[T] Arena::iter(self : Arena[T]) -> Iter[T] {
  self.values.iter()
}

///|
/// Iterates every handle and element pair in allocation order.
pub fn[T] Arena::iter2(self : Arena[T]) -> Iter2[ArenaId[T], T] {
  Iter2(self.ids().map(id => (id, self.values[id.index])))
}

///|
/// Exposes all allocated elements as a contiguous slice.
pub fn[T] Arena::as_view(self : Arena[T]) -> ArrayView[T] {
  self.values[:]
}

///|
/// Copies all allocated elements into a fresh array.
pub fn[T] Arena::to_array(self : Arena[T]) -> Array[T] {
  self.values.copy()
}

///|
pub extend Arena with Eq::{equal, not_equal}

///|
pub impl[T : Hash] Hash for Arena[T] with fn hash_combine(self, hasher) {
  Hash::hash_combine(self.values, hasher)
}

///|
pub extend Arena with Hash::{hash, hash_combine}

///|
pub impl[T : Show] Show for Arena[T] with fn output(self, logger) {
  logger.write_string("Arena([")
  for i in 0..<self.values.length() {
    if i > 0 {
      logger.write_string(", ")
    }
    Show::output(self.values[i], logger)
  }
  logger.write_string("])")
}

///|
pub extend Arena with Show::{to_string, output}

///|
pub extend Arena with Debug::{to_repr}

///|
pub impl[T] Default for Arena[T] with fn default() {
  Arena::new()
}

///|
pub extend Arena with Default::{default}
