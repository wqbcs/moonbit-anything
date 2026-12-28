///|
test "CS-180 InputKind parse/to_string 封闭集回环" {
  for name in ["argv", "stateful", "http"] {
    match @model.InputKind::parse(name) {
      Some(kind) => assert_eq(kind.to_string(), name)
      None => fail("InputKind::parse failed: " + name)
    }
  }
  assert_true(@model.InputKind::parse("call") is None)
  assert_true(@model.InputKind::parse("") is None)
}
