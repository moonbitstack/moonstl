///|
fn options_of(args : @attr.Args, where_ : String) -> @phf.PhfOptions raise {
  let build : @phf.PhfBuild = match args.str("build") {
    None => @phf.phf_options.build
    Some("search") => Search
    Some("quick") => Quick
    Some("minimal") => Minimal
    Some(other) =>
      raise Refused(
        "\{where_}: `build` is search, quick or minimal, not `\{other}`",
      )
  }
  let seed = match args.str("seed") {
    None => @phf.phf_options.seed
    Some(text) =>
      match digits(text) {
        Some((false, n, _)) if n <= 0x7FFFFFFFUL =>
          n.reinterpret_as_int64().to_int()
        _ => raise Refused("\{where_}: `seed` is a whole number, not `\{text}`")
      }
  }
  { build, seed, }
}

///|
/// The layout for the keys, from the same builder the program would run, so the
/// table generated here and one built at run time agree field for field.
fn layout_of(
  keys : Array[Key],
  options : @phf.PhfOptions,
  where_ : String,
) -> @phf.PhfLayout raise {
  let wrong = fn(k : Key) -> Unit raise {
    raise Refused(
      "\{where_}: every key has one type; \{k.type_name()} sits among \{keys[0].type_name()} keys",
    )
  }
  try {
    match keys {
      [] | [Text(_), ..] => {
        let b : @phf.PhfBuilder[String, Unit] = @phf.PhfBuilder::new(
          phf_options=options,
        )
        for k in keys {
          guard k is Text(s) else { wrong(k) }
          b.entry(s, ())
        }
        b.build().layout()
      }
      [Int(_), ..] => {
        let b : @phf.PhfBuilder[Int32, Unit] = @phf.PhfBuilder::new(
          phf_options=options,
        )
        for k in keys {
          guard k is Int(n) else { wrong(k) }
          b.entry(n, ())
        }
        b.build().layout()
      }
      [Int64(_), ..] => {
        let b : @phf.PhfBuilder[Int64, Unit] = @phf.PhfBuilder::new(
          phf_options=options,
        )
        for k in keys {
          guard k is Int64(n) else { wrong(k) }
          b.entry(n, ())
        }
        b.build().layout()
      }
      [UInt64(_), ..] => {
        let b : @phf.PhfBuilder[UInt64, Unit] = @phf.PhfBuilder::new(
          phf_options=options,
        )
        for k in keys {
          guard k is UInt64(n) else { wrong(k) }
          b.entry(n, ())
        }
        b.build().layout()
      }
    }
  } catch {
    @spec.Refused::DuplicateValue =>
      raise Refused("\{where_}: a key is written twice")
    Refused(_) as e => raise e
    e => raise Refused("\{where_}: no layout for these keys: \{e}")
  }
}

///|
fn layout_source(layout : @phf.PhfLayout) -> String {
  let disps = layout.disps.map(d => d.to_string()).join(", ")
  "{ build: \{layout.build}, salt: \{layout.salt}, buckets: \{layout.buckets}, table_len: \{layout.table_len}, length: \{layout.length}, disps: [\{disps}] }"
}

///|
/// The code for one annotated list.
fn table_code(
  note : @attribute.Attribute,
  table : Table,
  binder : String,
  ty : @syntax.Type?,
  expr : @syntax.Expr,
  public : Bool,
  file : String,
) -> String raise {
  let where_ = "\{file}:\{note.loc.start.lnum}:\{note.loc.start.column()}"
  let args = spec(@attr.name_of(note).unwrap()).bind(note) catch {
    e => raise Refused("\{where_}: \{e}")
  }
  let (key_type, value_type) = element_types(ty, table, where_)
  guard expr is Array(exprs~, ..) else {
    raise Refused(
      "\{where_}: the list is written out, `[...]`, so its keys can be read now",
    )
  }
  let keys = []
  for item in exprs {
    if table.is_set() {
      keys.push(key_of(item))
    } else {
      guard item is Tuple(exprs=pair, ..) && pair.length() == 2 else {
        raise Refused(
          "\{at_expr(item)}: a map's entry is a pair, `(key, value)`",
        )
      }
      keys.push(key_of(pair.iter().head().unwrap()))
    }
  }
  if keys is [first, ..] && first.type_name() != key_type {
    raise Refused(
      "\{where_}: the keys are \{first.type_name()} but the list says \{key_type}",
    )
  }
  guard key_type is ("String" | "Int" | "Int64" | "UInt64") else {
    raise Refused(
      "\{where_}: a key is String, Int, Int64 or UInt64, not \{key_type}",
    )
  }
  let layout = layout_of(keys, options_of(args, where_), where_)
  let name = args.str("name").unwrap_or(binder + "_phf")
  let table_type = match value_type {
    Some(v) => "@phf.\{table.type_name()}[\{key_type}, \{v}]"
    None => "@phf.\{table.type_name()}[\{key_type}]"
  }
  let vis = if public { "pub " } else { "" }
  (
    $|let \{name}_layout : @phf.PhfLayout = \{layout_source(layout)}
    $|
    $|\{vis}let \{name} : \{table_type} = @phf.\{table.type_name()}::from_layout(\{name}_layout, \{binder}) catch {
    $|  _ => abort("\{name}: the layout no longer fits `\{binder}`; run the #phf generator again")
    $|}
  )
}

///|
fn file_of(decl : @gen.Decl) -> String {
  match decl {
    Struct(file~, ..) | Enum(file~, ..) | Func(file~, ..) | Other(file~, ..) =>
      file
  }
}

///|
impl @gen.Generator for Phf with fn generate(_, decls) {
  let out = []
  for decl in decls {
    let attrs = match decl.raw() {
      TopLetDef(attrs~, ..) => attrs
      _ => decl.attrs()
    }
    for attr in attrs {
      if @attr.name_of(attr) is None && attr.raw.has_prefix("#phf.") {
        raise Refused(
          "\{file_of(decl)}:\{attr.loc.start.lnum}:\{attr.loc.start.column()}: `\{attr.raw}` does not parse as an annotation",
        )
      }
    }
    let notes = @attr.under(attrs, "phf")
    guard notes is [note, .. rest] else { continue }
    let where_ = "\{file_of(decl)}:\{note.loc.start.lnum}:\{note.loc.start.column()}"
    guard Table::of(@attr.name_of(note).unwrap_or("")) is Some(table) else {
      raise Refused("\{where_}: `\{note.raw}` is not a moonstl annotation")
    }
    if rest is [second, ..] {
      raise Refused(
        "\{file_of(decl)}:\{second.loc.start.lnum}:\{second.loc.start.column()}: one list makes one table",
      )
    }
    guard decl.raw() is TopLetDef(binder~, ty~, expr~, vis~, ..) else {
      raise Refused("\{where_}: the annotation goes on a top-level `let`")
    }
    out.push(
      table_code(
        note,
        table,
        binder.name,
        ty,
        expr,
        vis is Pub(..),
        file_of(decl),
      ),
    )
  }
  @quote.items(out.join("\n\n")).render()
}
