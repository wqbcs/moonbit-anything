///|
test "CS-176 ActionKind parse/to_string 封闭集回环" {
  for name in ["call", "ctor", "method", "http"] {
    match @model.ActionKind::parse(name) {
      Some(kind) => assert_eq(kind.to_string(), name)
      None => fail("ActionKind::parse failed: " + name)
    }
  }
  assert_true(@model.ActionKind::parse("unknown") is None)
  assert_true(@model.ActionKind::parse("") is None)
}

///|
test "CS-176 ActionKind is_stateful 只对 ctor/method 为真" {
  assert_true(@model.Ctor.is_stateful())
  assert_true(@model.Method.is_stateful())
  assert_false(@model.Call.is_stateful())
  assert_false(@model.Http.is_stateful())
}
