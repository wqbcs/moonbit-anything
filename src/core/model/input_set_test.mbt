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
