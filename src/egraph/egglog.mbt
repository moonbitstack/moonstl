///| Relational E-Graph and semi-naive Datalog equality saturation engine
/// (`Egglog`, inspired by Zhang et al., PLDI 2023).

///|
priv struct RelTable {
  arity : Int32
  is_func : Bool
  merge_fn : ((Value, Value) -> Value)?
  mut rows : Map[Array[Value], Value]
  mut total : Array[Array[Value]]
  mut delta : Array[Array[Value]]
  mut next_delta : Array[Array[Value]]
}

///|
/// Unified relational E-Graph & semi-naive Datalog engine supporting typed
/// relations, functional/lattice tables, conjunctive relational E-matching,
/// congruence rebuilding, and verifiable shortest proof chains (`explain_equiv`).
struct Egglog {
  dsu : @tree.DisjointSet
  tables : Map[String, RelTable]
  proof : ProofGraph
}

///|
/// Creates an empty [`Egglog`] database.
pub fn Egglog::new() -> Egglog {
  { dsu: @tree.DisjointSet::new(), tables: Map([]), proof: ProofGraph::new(), }
}

///|
/// Allocates a fresh equivalence class handle.
pub fn Egglog::fresh(self : Egglog) -> EClassId {
  let raw = self.dsu.add()
  self.proof.add_node()
  { value: raw, }
}

///|
/// Canonical representative of `id`.
pub fn Egglog::find(self : Egglog, id : EClassId) -> EClassId {
  { value: self.dsu.find(id.value), }
}

///|
/// Whether `a` and `b` are currently equivalent.
pub fn Egglog::equiv(self : Egglog, a : EClassId, b : EClassId) -> Bool {
  self.dsu.connected(a.value, b.value)
}

///|
/// Number of distinct equivalence classes.
pub fn Egglog::class_count(self : Egglog) -> Int32 {
  self.dsu.set_count()
}

///|
fn Egglog::canon_val(self : Egglog, v : Value) -> Value {
  match v {
    Id(cid) => Id(self.find(cid))
    _ => v
  }
}

///|
fn Egglog::canon_tuple(self : Egglog, xs : Array[Value]) -> Array[Value] {
  xs.map(v => self.canon_val(v))
}

///|
/// Declares a Datalog predicate relation `name` with `arity` columns.
pub fn Egglog::define_relation(
  self : Egglog,
  name : String,
  arity : Int32,
) -> Unit {
  if !self.tables.contains(name) {
    self.tables.set(name, {
      arity,
      is_func: false,
      merge_fn: None,
      rows: Map([]),
      total: [],
      delta: [],
      next_delta: [],
    })
  }
}

///|
/// Declares a function or lattice table `name` taking `arity` key columns and
/// mapping to one output column. When `merge` is omitted, colliding `Value::Id`
/// outputs are unified via congruence closure; when `merge` is supplied,
/// colliding outputs are combined by `merge(old, new)`.
pub fn Egglog::define_function(
  self : Egglog,
  name : String,
  arity : Int32,
  merge? : (Value, Value) -> Value,
) -> Unit {
  if !self.tables.contains(name) {
    self.tables.set(name, {
      arity,
      is_func: true,
      merge_fn: merge,
      rows: Map([]),
      total: [],
      delta: [],
      next_delta: [],
    })
  }
}

///|
/// Unifies `a` and `b`, recording `reason` in the proof forest for
/// [`Egglog::explain_equiv`].
pub fn Egglog::union(
  self : Egglog,
  a : EClassId,
  b : EClassId,
  reason~ : String = "axiom",
) -> EClassId {
  let ra = self.find(a)
  let rb = self.find(b)
  if ra == rb {
    return ra
  }
  self.proof.record_edge(a.value, b.value, reason)
  let _ = self.dsu.union(ra.value, rb.value)
  self.find(ra)
}

///|
/// Inserts a fact tuple into relation `name`, returning `true` if newly added.
pub fn Egglog::insert_fact(
  self : Egglog,
  name : String,
  args : ArrayView[Value],
) -> Bool {
  let tbl = match self.tables.get(name) {
    Some(t) => t
    None => abort("moonstl: unknown egglog relation '\{name}'")
  }
  if args.length() != tbl.arity {
    abort("moonstl: egglog relation '\{name}' expects arity \{tbl.arity}")
  }
  let key = self.canon_tuple(args.to_owned())
  if tbl.rows.contains(key) {
    return false
  }
  tbl.rows.set(key, Int(0L))
  tbl.total.push(key)
  tbl.next_delta.push(key)
  true
}

///|
/// Sets or merges `func(args...) = val`, unifying colliding `Id` outputs or
/// applying the table's lattice merge function. Returns `true` if the table or
/// e-graph changed.
pub fn Egglog::set_func(
  self : Egglog,
  name : String,
  args : ArrayView[Value],
  val : Value,
  reason~ : String = "set",
) -> Bool {
  let tbl = match self.tables.get(name) {
    Some(t) => t
    None => abort("moonstl: unknown egglog function '\{name}'")
  }
  if args.length() != tbl.arity {
    abort("moonstl: egglog function '\{name}' expects arity \{tbl.arity}")
  }
  let key = self.canon_tuple(args.to_owned())
  let cval = self.canon_val(val)
  match tbl.rows.get(key) {
    None => {
      tbl.rows.set(key, cval)
      let full = key.copy()
      full.push(cval)
      tbl.total.push(full)
      tbl.next_delta.push(full)
      true
    }
    Some(existing) => {
      let c_old = self.canon_val(existing)
      if c_old == cval {
        return false
      }
      let merged = match tbl.merge_fn {
        Some(f) => self.canon_val(f(c_old, cval))
        None =>
          match (c_old, cval) {
            (Id(a), Id(b)) => Id(self.union(a, b, reason~))
            _ => cval
          }
      }
      if merged == c_old {
        return false
      }
      tbl.rows.set(key, merged)
      let full = key.copy()
      full.push(merged)
      tbl.total.push(full)
      tbl.next_delta.push(full)
      true
    }
  }
}

///|
/// Interns a term `func(args...)`, returning its existing canonical `EClassId`
/// or allocating a fresh one.
pub fn Egglog::app(
  self : Egglog,
  name : String,
  args : ArrayView[Value],
) -> EClassId {
  let tbl = match self.tables.get(name) {
    Some(t) => t
    None => abort("moonstl: unknown egglog function '\{name}'")
  }
  if args.length() != tbl.arity {
    abort("moonstl: egglog function '\{name}' expects arity \{tbl.arity}")
  }
  let key = self.canon_tuple(args.to_owned())
  match tbl.rows.get(key) {
    Some(Id(cid)) => self.find(cid)
    Some(_) => abort("moonstl: function '\{name}' does not return Value::Id")
    None => {
      let cid = self.fresh()
      let _ = self.set_func(name, key[:], Id(cid))
      cid
    }
  }
}

///|
/// Looks up the current canonical output of `func(args...)`.
pub fn Egglog::lookup(
  self : Egglog,
  name : String,
  args : ArrayView[Value],
) -> Value? {
  match self.tables.get(name) {
    None => None
    Some(tbl) => {
      let key = self.canon_tuple(args.to_owned())
      match tbl.rows.get(key) {
        Some(v) => Some(self.canon_val(v))
        None => None
      }
    }
  }
}

///|
/// Returns all canonical tuples currently stored in relation or function `name`.
pub fn Egglog::tuples(self : Egglog, name : String) -> Array[Array[Value]] {
  match self.tables.get(name) {
    None => []
    Some(tbl) => tbl.total.copy()
  }
}

///|
/// Restores congruence closure across all tables, canonicalizing `Value::Id`
/// columns and merging colliding function entries until fixpoint.
pub fn Egglog::rebuild(self : Egglog) -> Bool {
  let mut any_changed = false
  let mut progress = true
  while progress {
    progress = false
    for _, tbl in self.tables {
      let fresh_rows : Map[Array[Value], Value] = Map([])
      let mut table_dirty = false
      for key, val in tbl.rows {
        let ck = self.canon_tuple(key)
        let cv = self.canon_val(val)
        if ck != key || cv != val {
          table_dirty = true
        }
        if !tbl.is_func {
          fresh_rows.set(ck, Int(0L))
        } else {
          match fresh_rows.get(ck) {
            None => fresh_rows.set(ck, cv)
            Some(prev) => {
              let cp = self.canon_val(prev)
              if cp != cv {
                table_dirty = true
                let merged = match tbl.merge_fn {
                  Some(f) => self.canon_val(f(cp, cv))
                  None =>
                    match (cp, cv) {
                      (Id(a), Id(b)) =>
                        Id(self.union(a, b, reason="congruence"))
                      _ => cv
                    }
                }
                fresh_rows.set(ck, merged)
                if merged != cp {
                  progress = true
                  any_changed = true
                }
              }
            }
          }
        }
      }
      if table_dirty || tbl.total.length() != fresh_rows.length() {
        tbl.rows = fresh_rows
        let rebuilt : Array[Array[Value]] = []
        for k, v in fresh_rows {
          if tbl.is_func {
            let full = k.copy()
            full.push(v)
            rebuilt.push(full)
          } else {
            rebuilt.push(k)
          }
        }
        tbl.total = rebuilt
        if table_dirty {
          tbl.next_delta = rebuilt.copy()
          any_changed = true
        }
      }
    }
  }
  any_changed
}
