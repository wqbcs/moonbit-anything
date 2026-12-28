///|
test "CS-179 RecordingKind parse/to_string 封闭集回环" {
  for name in ["call", "http", "stateful"] {
    match @model.RecordingKind::parse(name) {
      Some(kind) => assert_eq(kind.to_string(), name)
      None => fail("RecordingKind::parse failed: " + name)
    }
  }
  assert_true(@model.RecordingKind::parse("argv") is None)
  assert_true(@model.RecordingKind::parse("") is None)
}

///|
test "CS-179 RecordingKind of_action 动作种类归并" {
  let to_name = fn(kind : @model.ActionKind) -> String {
    @model.RecordingKind::of_action(kind).to_string()
  }
  assert_eq(to_name(@model.Call), "call")
  assert_eq(to_name(@model.Http), "http")
  assert_eq(to_name(@model.Ctor), "stateful")
  assert_eq(to_name(@model.Method), "stateful")
}
