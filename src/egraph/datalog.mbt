///| Semi-naive Datalog fixpoint evaluator and cardinality-ordered conjunctive
/// relational E-matching for [`Egglog`].

///|
fn match_row(
  args : Array[Term],
  row : Array[Value],
  env : Map[String, Value],
) -> Map[String, Value]? {
  if args.length() != row.length() {
    return None
  }
  let next = env.copy()
  for i in 0..<args.length() {
    match args[i] {
      Lit(v) => if row[i] != v { return None }
      Var(name) =>
        match next.get(name) {
          Some(bound) => if bound != row[i] { return None }
          None => next.set(name, row[i])
        }
    }
  }
  Some(next)
}

///|
fn Egglog::eval_join(
  self : Egglog,
  body : Array[Atom],
  pivot : Int32,
) -> Array[Map[String, Value]] {
  let k = body.length()
  if k == 0 {
    return [Map([])]
  }
  let piv_atom = body[pivot]
  let piv_tbl = match self.tables.get(piv_atom.relation) {
    Some(t) => t
    None => return []
  }
  if piv_tbl.delta.is_empty() {
    return []
  }
  let mut envs : Array[Map[String, Value]] = []
  for row in piv_tbl.delta {
    match match_row(piv_atom.args, row, Map([])) {
      Some(e) => envs.push(e)
      None => ()
    }
  }
  if envs.is_empty() {
    return []
  }
  // Order remaining atoms by ascending table cardinality for tight joins.
  let rest : Array[(Int32, Int32)] = []
  for idx in 0..<k {
    if idx != pivot {
      let sz = match self.tables.get(body[idx].relation) {
        Some(t) => t.total.length()
        None => 0
      }
      rest.push((sz, idx))
    }
  }
  rest.sort_by((a, b) => a.0.compare(b.0))
  for entry in rest {
    let atom = body[entry.1]
    let tbl = match self.tables.get(atom.relation) {
      Some(t) => t
      None => return []
    }
    let next_envs : Array[Map[String, Value]] = []
    for env in envs {
      for row in tbl.total {
        match match_row(atom.args, row, env) {
          Some(e) => next_envs.push(e)
          None => ()
        }
      }
    }
    envs = next_envs
    if envs.is_empty() {
      break
    }
  }
  envs
}

///|
fn resolve_term(term : Term, env : Map[String, Value]) -> Value {
  match term {
    Lit(v) => v
    Var(name) =>
      match env.get(name) {
        Some(v) => v
        None => abort("moonstl: unbound egglog variable '\{name}'")
      }
  }
}

///|
/// Runs semi-naive Datalog + equality saturation over `rules` up to
/// `iter_limit` rounds, returning `true` if fixpoint was reached.
pub fn Egglog::run(
  self : Egglog,
  rules : ArrayView[DatalogRule],
  iter_limit~ : Int32 = 32,
) -> Bool raise @spec.Refused {
  if iter_limit <= 0 {
    raise @spec.Refused::Capacity(got=iter_limit)
  }
  let _ = self.rebuild()
  for _, tbl in self.tables {
    tbl.delta = tbl.total.copy()
    tbl.next_delta = []
  }
  for _ in 0..<iter_limit {
    let pending : Array[(String, Array[Action], Map[String, Value])] = []
    for rule in rules {
      let k = rule.body.length()
      if k == 0 {
        pending.push((rule.name, rule.actions, Map([])))
      } else {
        for pivot in 0..<k {
          for env in self.eval_join(rule.body, pivot) {
            pending.push((rule.name, rule.actions, env))
          }
        }
      }
    }
    let mut changed = false
    for item in pending {
      let (rname, actions, env0) = item
      let env = env0.copy()
      for act in actions {
        match act {
          Insert(rel, terms) => {
            let vals = terms.map(t => resolve_term(t, env))
            if self.insert_fact(rel, vals[:]) {
              changed = true
            }
          }
          Set(func, terms, out_t) => {
            let vals = terms.map(t => resolve_term(t, env))
            let out_v = resolve_term(out_t, env)
            if self.set_func(func, vals[:], out_v, reason=rname) {
              changed = true
            }
          }
          Union(ta, tb) =>
            match (resolve_term(ta, env), resolve_term(tb, env)) {
              (Id(a), Id(b)) =>
                if !self.equiv(a, b) {
                  let _ = self.union(a, b, reason=rname)
                  changed = true
                }
              _ => abort("moonstl: Union action expects Value::Id operands")
            }
          LetApp(vname, func, terms) => {
            let vals = terms.map(t => resolve_term(t, env))
            let before = self.class_count()
            let cid = self.app(func, vals[:])
            if self.class_count() != before {
              changed = true
            }
            env.set(vname, Id(cid))
          }
        }
      }
    }
    if self.rebuild() {
      changed = true
    }
    let mut has_delta = false
    for _, tbl in self.tables {
      tbl.delta = tbl.next_delta.copy()
      tbl.next_delta = []
      if !tbl.delta.is_empty() {
        has_delta = true
      }
    }
    if !changed && !has_delta {
      return true
    }
  }
  false
}

///|
/// Extracts a shortest verified proof chain justifying `a == b`, or `None` if
/// `a` and `b` are not equivalent.
pub fn Egglog::explain_equiv(
  self : Egglog,
  a : EClassId,
  b : EClassId,
) -> Array[ExplainStep]? {
  if !self.equiv(a, b) {
    return None
  }
  self.proof.shortest_path(a.value, b.value)
}

///|
/// Independently verifies that every step in `steps` is a recorded proof edge
/// forming a contiguous chain from `a` to `b`.
pub fn Egglog::verify_explanation(
  self : Egglog,
  a : EClassId,
  b : EClassId,
  steps : ArrayView[ExplainStep],
) -> Bool {
  if steps.length() == 0 {
    return a == b
  }
  if steps[0].from != a {
    return false
  }
  let mut cur = a
  for step in steps {
    if step.from != cur {
      return false
    }
    if !self.proof.has_edge(step.from.value, step.to.value, step.rule) {
      return false
    }
    cur = step.to
  }
  cur == b
}
