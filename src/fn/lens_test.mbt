// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
#derive(Eq, Debug)
priv struct Inner {
  port : Int32
  host : String
}

///|
#derive(Eq, Debug)
priv struct Outer {
  inner : Inner
  label : String?
}

///|
test "Lens laws (GetPut, PutGet, PutPut) and composition" {
  let inner_lens : @fn.Lens[Outer, Inner] = @fn.Lens::new(
    get=fn(o) { o.inner },
    set=fn(o, inner) { { ..o, inner, } },
  )
  let port_lens : @fn.Lens[Inner, Int32] = @fn.Lens::new(get=fn(i) { i.port }, set=fn(
    i,
    port,
  ) {
    { ..i, port, }
  })
  let outer_port = inner_lens.compose(port_lens)
  let sample : Outer = {
    inner: { port: 8080, host: "localhost", },
    label: Some("api"),
  }
  // GetPut: set(s, get(s)) == s
  assert_eq(outer_port.set(sample, outer_port.get(sample)), sample)
  // PutGet: get(set(s, a)) == a
  assert_eq(outer_port.get(outer_port.set(sample, 9090)), 9090)
  // PutPut: set(set(s, a), b) == set(s, b)
  assert_eq(
    outer_port.set(outer_port.set(sample, 3000), 4000),
    outer_port.set(sample, 4000),
  )
  assert_eq(outer_port.modify(sample, fn(p) { p + 1 }).inner.port, 8081)
}

///|
test "OptionalLens modify and compose" {
  let label_lens : @fn.OptionalLens[Outer, String] = @fn.OptionalLens::new(
    get=fn(o) { o.label },
    set=fn(o, label) { { ..o, label: Some(label), } },
  )
  let with_label : Outer = {
    inner: { port: 80, host: "h", },
    label: Some("v1"),
  }
  let no_label : Outer = { inner: { port: 80, host: "h", }, label: None, }
  assert_eq(label_lens.modify(with_label, fn(s) { s + "!" }).label, Some("v1!"))
  assert_eq(label_lens.modify(no_label, fn(s) { s + "!" }).label, None)
}
