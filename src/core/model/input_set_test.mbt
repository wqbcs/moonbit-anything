///|
test "CS-32 input_set_to_plan_text：i/c id 按顺序重编号为 c0001…" {
  let input_set = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"hello\",\"items\":[{\"id\":\"i0001\",\"kind\":\"argv\",\"argv\":[\"--help\"],\"stdin\":\"\"},{\"id\":\"c9001\",\"kind\":\"argv\",\"argv\":[],\"stdin\":\"x\",\"cwd\":\"sub\",\"env\":{\"A\":\"1\"}}]}"
  let plan = @model.input_set_to_plan_text(input_set, unit="hello") catch {
    _ => ""
  }
  let items = @model.parse_plan_items(plan) catch { _ => [] }
  assert_eq(items.length(), 2)
  assert_eq(items[0].id(), "c0001")
  assert_eq(items[0].argv(), ["--help"])
  assert_eq(items[1].id(), "c0002")
  assert_eq(items[1].stdin_text(), "x")
  assert_eq(items[1].cwd(), "sub")
  assert_eq(items[1].env().get("A"), Some("1"))
}

///|
test "CS-32 input_set_to_plan_text：schema/unit/kind/id/空 items 校验拒绝（4）" {
  let code = fn(text : String, unit : String) -> Int32 {
    let status = try {
      ignore(@model.input_set_to_plan_text(text, unit~))
      0
    } catch {
      err => err.exit_code()
    }
    status
  }
  let base = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"u\",\"items\":[{\"id\":\"i0001\",\"kind\":\"argv\",\"argv\":[],\"stdin\":\"\"}]}"
  assert_eq(code(base, "u"), 0)
  assert_eq(code(base, "other"), 4)
  assert_eq(
    code(
      "{\"schema\":\"moonbit-anything/input-set@2\",\"unit\":\"u\",\"items\":[{\"id\":\"i0001\"}]}",
      "u",
    ),
    4,
  )
  assert_eq(
    code(
      "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"u\",\"items\":[]}",
      "u",
    ),
    4,
  )
  assert_eq(
    code(
      "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"u\",\"items\":[{\"id\":\"i0001\",\"kind\":\"http\",\"method\":\"GET\"}]}",
      "u",
    ),
    4,
  )
  assert_eq(
    code(
      "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"u\",\"items\":[{\"id\":\"x1\",\"kind\":\"argv\"}]}",
      "u",
    ),
    4,
  )
  assert_eq(
    code(
      "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"u\",\"items\":[{\"id\":\"i0001\",\"kind\":\"argv\",\"argv\":[1]}]}",
      "u",
    ),
    4,
  )
}

///|
test "W37 / RF-51 input_set_to_plan_text 支持 kind=stateful（重编号、字段透传、混用/非法拒绝 4）" {
  let input_set = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"s\",\"items\":[{\"id\":\"i0001\",\"kind\":\"stateful\",\"op\":\"ctor\",\"class\":\"TextStats\",\"args\":[\"|\"]},{\"id\":\"i0002\",\"kind\":\"stateful\",\"op\":\"method\",\"handle\":\"h1\",\"method\":\"add\",\"args\":[\"x\"]},{\"id\":\"i0003\",\"kind\":\"stateful\",\"op\":\"method\",\"handle\":\"h1\",\"method\":\"stats\"}]}"
  let plan = @model.input_set_to_plan_text(input_set, unit="s") catch {
    _ => ""
  }
  let actions = @model.parse_stateful_plan_actions(plan) catch { _ => [] }
  assert_eq(actions.length(), 3)
  assert_eq(actions[0].id(), "c0001")
  assert_eq(actions[0].kind(), "ctor")
  assert_eq(actions[1].id(), "c0002")
  assert_eq(actions[2].id(), "c0003")
  assert_true(
    @model.stateful_request_line(actions[0]).contains(
      "\"class\":\"TextStats\",\"args\":[\"|\"]",
    ),
  )
  assert_true(
    @model.stateful_request_line(actions[1]).contains(
      "\"handle\":\"h1\",\"method\":\"add\",\"args\":[\"x\"]",
    ),
  )
  assert_true(@model.stateful_request_line(actions[2]).contains("\"args\":[]"))
  let mixed = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"s\",\"items\":[{\"id\":\"i0001\",\"kind\":\"argv\",\"argv\":[]},{\"id\":\"i0002\",\"kind\":\"stateful\",\"op\":\"ctor\",\"class\":\"T\"}]}"
  let mixed_code = try {
    ignore(@model.input_set_to_plan_text(mixed, unit="s"))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(mixed_code, 4)
  let bad_cases : Array[String] = [
    "{\"items\":[{\"id\":\"i0001\",\"kind\":\"stateful\"}]}", "{\"items\":[{\"id\":\"i0001\",\"kind\":\"stateful\",\"op\":\"ctor\"}]}",
    "{\"items\":[{\"id\":\"i0001\",\"kind\":\"stateful\",\"op\":\"method\",\"handle\":\"h1\"}]}",
    "{\"items\":[{\"id\":\"i0001\",\"kind\":\"stateful\",\"op\":\"ctor\",\"class\":\"T\",\"args\":\"x\"}]}",
    "{\"items\":[{\"id\":\"x1\",\"kind\":\"stateful\",\"op\":\"ctor\",\"class\":\"T\"}]}",
  ]
  for body in bad_cases {
    let text = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"s\"," +
      body[1:].to_owned()
    let code = try {
      ignore(@model.input_set_to_plan_text(text, unit="s"))
      0
    } catch {
      err => err.exit_code()
    }
    assert_eq(code, 4)
  }
}
