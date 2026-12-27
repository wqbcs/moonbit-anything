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

///|
/// W117 / CS-122：input_set_to_plan_text 支持 kind=http（重编号、字段透传、混用/非法拒绝 4）。
test "W117 / CS-122 input_set_to_plan_text 支持 kind=http（重编号、字段透传、混用/非法拒绝）" {
  let input_set = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"h\",\"items\":[{\"id\":\"i0001\",\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/posts\"},{\"id\":\"c9002\",\"kind\":\"http\",\"method\":\"POST\",\"url\":\"http://127.0.0.1:$PORT/posts\",\"headers\":{\"content-type\":\"application/json\"},\"body\":\"{\\\"title\\\":\\\"a\\\"}\"}]}"
  let plan = @model.input_set_to_plan_text(input_set, unit="h") catch {
    _ => ""
  }
  let actions = @model.parse_http_plan_actions(plan) catch { _ => [] }
  assert_eq(actions.length(), 2)
  assert_eq(actions[0].id(), "c0001")
  assert_eq(actions[0].request_method(), "GET")
  assert_eq(actions[0].request_url(), "http://127.0.0.1:$PORT/posts")
  assert_eq(actions[1].id(), "c0002")
  assert_eq(actions[1].request_method(), "POST")
  assert_eq(actions[1].request_headers().length(), 1)
  let mixed = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"h\",\"items\":[{\"id\":\"i0001\",\"kind\":\"argv\",\"argv\":[]},{\"id\":\"i0002\",\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"}]}"
  let mixed_code = try {
    ignore(@model.input_set_to_plan_text(mixed, unit="h"))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(mixed_code, 4)
  let bad_cases : Array[String] = [
    "{\"id\":\"i0001\",\"kind\":\"http\",\"url\":\"http://x\"}", "{\"id\":\"i0001\",\"kind\":\"http\",\"method\":\"GET\"}",
    "{\"id\":\"i0001\",\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://x\",\"headers\":[]}",
    "{\"id\":\"i0001\",\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://x\",\"body\":1}",
    "{\"id\":\"i0001\",\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://x\",\"body\":{\"sha256\":\"x\"}}",
  ]
  for body in bad_cases {
    let text = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"h\",\"items\":[" +
      body +
      "]}"
    let code = try {
      ignore(@model.input_set_to_plan_text(text, unit="h"))
      0
    } catch {
      err => err.exit_code()
    }
    assert_eq(code, 4)
  }
}

///|
/// W117 / CS-122：HTTP 计划观测补齐 input（录制要求 t=http 动作带 input）。
test "W117 / CS-122 merge_http_plan_inputs：HTTP observed 行补齐 method/url/headers/body" {
  let input_set = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"h\",\"items\":[{\"id\":\"i0001\",\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/posts\"},{\"id\":\"i0002\",\"kind\":\"http\",\"method\":\"POST\",\"url\":\"http://127.0.0.1:$PORT/posts\",\"headers\":{\"content-type\":\"application/json\"},\"body\":\"{\\\"title\\\":\\\"a\\\"}\"}]}"
  let plan = @model.input_set_to_plan_text(input_set, unit="h") catch {
    _ => ""
  }
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"h\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let observed : Array[String] = [
    header, "{\"t\":\"http\",\"id\":\"c0001\",\"expect\":{\"status\":200}}", "{\"t\":\"http\",\"id\":\"c0002\",\"expect\":{\"status\":201}}",
  ]
  let merged = @model.merge_http_plan_inputs(plan, observed) catch { _ => [] }
  assert_eq(merged.length(), 3)
  assert_true(
    merged[1].contains(
      "\"input\":{\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/posts\"",
    ),
  )
  assert_true(merged[2].contains("\"method\":\"POST\""))
  assert_true(
    merged[2].contains("\"headers\":{\"content-type\":\"application/json\"}"),
  )
  let short : Array[String] = [header]
  let code = try {
    ignore(@model.merge_http_plan_inputs(plan, short))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
}

///|
/// W119 / CS-124：plan_text_maybe_input_set——input-set@1 自动转为 plan（argv/http），
/// 其它计划文本与非法 JSON 原样返回（交给后续计划解析决定错误）。
test "W119 / CS-124 plan_text_maybe_input_set：input-set@1 转 plan，其它文本原样" {
  let argv_set = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"hello\",\"items\":[{\"id\":\"i0001\",\"kind\":\"argv\",\"argv\":[\"--help\"],\"stdin\":\"\"}]}"
  let converted = @model.plan_text_maybe_input_set(argv_set) catch { _ => "" }
  let items = @model.parse_plan_items(converted) catch { _ => [] }
  assert_eq(items.length(), 1)
  assert_eq(items[0].id(), "c0001")
  assert_eq(items[0].argv(), ["--help"])
  let http_set = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"h\",\"items\":[{\"id\":\"i0001\",\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"}]}"
  let http_plan = @model.plan_text_maybe_input_set(http_set) catch { _ => "" }
  let actions = @model.parse_http_plan_actions(http_plan) catch { _ => [] }
  assert_eq(actions.length(), 1)
  assert_eq(actions[0].id(), "c0001")
  assert_eq(actions[0].request_method(), "GET")
  let raw_plan = "{\"schema\":\"moonbit-anything/fuzz@1\",\"items\":[{\"id\":\"c9001\",\"kind\":\"argv\",\"argv\":[]}]}"
  assert_eq(
    @model.plan_text_maybe_input_set(raw_plan) catch {
      _ => "?"
    },
    raw_plan,
  )
  assert_eq(
    @model.plan_text_maybe_input_set("not json") catch {
      _ => "?"
    },
    "not json",
  )
}
