///|
test "RD-02 ReduceInput 纯助手：drop/replace/stdin" {
  let input = @model.ReduceInput::new(["a", "b"], "x")
  let dropped = @model.drop_argv(input, 0)
  assert_eq(dropped.argv(), ["b"])
  assert_eq(dropped.stdin_text(), "x")
  // 越界返回副本
  assert_eq(@model.drop_argv(input, 5).argv(), ["a", "b"])
  let replaced = @model.replace_argv_arg(input, 1, "Z")
  assert_eq(replaced.argv(), ["a", "Z"])
  assert_eq(replaced.stdin_text(), "x")
  assert_eq(@model.replace_argv_arg(input, 9, "Z").argv(), ["a", "b"])
  let stdin_changed = @model.with_stdin(input, "y")
  assert_eq(stdin_changed.argv(), ["a", "b"])
  assert_eq(stdin_changed.stdin_text(), "y")
}

///|
test "RD-03/04 reduce_plan_text 单-item 计划可被 parse_plan_items 回读；expects_differ" {
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let text = @model.reduce_plan_text(
    header,
    @model.ReduceInput::new(["--x"], ""),
  )
  let items = @model.parse_plan_items(text)
  assert_eq(items.length(), 1)
  assert_eq(items[0].id(), "c9999")
  assert_eq(items[0].argv(), ["--x"])
  assert_eq(items[0].stdin_text(), "")
  // RD-04：expect 提取与比较
  let line = "{\"t\":\"call\",\"id\":\"c9999\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\"}}"
  let exp = @model.expect_of_observed_line(line)
  guard exp is Some(value) else { fail("expect missing") }
  assert_true(
    @model.expects_differ(
      value,
      Json::object(
        Map([("exit", Json::number(0.0)), ("stdout", Json::string("no"))]),
      ),
    ),
  )
  assert_false(@model.expects_differ(value, value))
  assert_true(@model.expect_of_observed_line("not json") is None)
  assert_true(@model.expect_of_observed_line("{\"t\":\"call\"}") is None)
}

///|
test "RD-05 reduction_json 结构：候选/确认/预算/步骤" {
  let source = @model.ReduceInput::new(["a", "b"], "xx")
  let reduced = @model.ReduceInput::new([], "x")
  let steps : Array[(String, @model.ReduceInput, Bool)] = [
    ("argv-drop", reduced, true),
    ("stdin-shrink", @model.ReduceInput::new([], ""), false),
  ]
  let json = @model.reduction_json(
    unit="fuzz",
    source~,
    reduced~,
    diverges=true,
    confirmed=true,
    evaluations=5,
    budget=50,
    budget_exhausted=false,
    steps~,
  )
  guard json
    is {
      "schema": String(schema),
      "unit": String(unit),
      "source": { "argv": Array(s_argv), "stdin": String(s_stdin), .. },
      "reduced": { "argv": Array(r_argv), "stdin": String(r_stdin), .. },
      "diverges": True,
      "confirmed": True,
      "evaluations": Number(evals, ..),
      "budget": Number(budget, ..),
      "budget_exhausted": False,
      "steps": Array(steps_json),
      ..
    } else {
    fail("bad reduction json")
  }
  assert_eq(schema, "moonbit-anything/reduction@1")
  assert_eq(unit, "fuzz")
  assert_eq(s_argv.length(), 2)
  assert_eq(s_stdin, "xx")
  assert_eq(r_argv.length(), 0)
  assert_eq(r_stdin, "x")
  assert_eq(evals.to_int(), 5)
  assert_eq(budget.to_int(), 50)
  assert_eq(steps_json.length(), 2)
  guard steps_json[0]
    is {
      "phase": String(phase),
      "candidate": { "stdin": String(c_stdin), .. },
      "diverges": True,
      ..
    } else {
    fail("bad step")
  }
  assert_eq(phase, "argv-drop")
  assert_eq(c_stdin, "x")
}

///|
test "CS-42 / RD-04 expects_differ / stateful_plan_diverges 透传浮点容差" {
  let left = @json.parse("{\"ok\":{\"words\":1,\"lines\":1}}") catch {
    _ => fail("json")
  }
  let right = @json.parse("{\"ok\":{\"words\":1,\"lines\":1.01}}") catch {
    _ => fail("json")
  }
  assert_true(@model.expects_differ(left, right))
  assert_false(@model.expects_differ(left, right, tolerance=0.05))
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"s\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let line_left = "{\"t\":\"method\",\"id\":\"c9990\",\"input\":{\"handle\":\"h1\",\"method\":\"stats\",\"args\":[]},\"expect\":{\"ok\":{\"words\":1,\"lines\":1}}}"
  let line_right = "{\"t\":\"method\",\"id\":\"c9990\",\"input\":{\"handle\":\"h1\",\"method\":\"stats\",\"args\":[]},\"expect\":{\"ok\":{\"words\":1,\"lines\":1.01}}}"
  let left_lines : Array[String] = [header, line_left]
  let right_lines : Array[String] = [header, line_right]
  assert_true(@model.stateful_plan_diverges(left_lines, right_lines))
  assert_false(
    @model.stateful_plan_diverges(left_lines, right_lines, tolerance=0.05),
  )
}

///|
test "W67 / CS-72 reduce_plan_text 透传 cwd 与非空 env（默认不写键）" {
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let input = @model.ReduceInput::new(["--x"], "")
  let plain = @model.reduce_plan_text(header, input)
  assert_true(!plain.contains("\"cwd\""))
  assert_true(!plain.contains("\"env\""))
  let env : Map[String, String] = Map([("B", "2"), ("A", "1")])
  let text = @model.reduce_plan_text(header, input, cwd="work/sub", env~)
  let items = @model.parse_plan_items(text)
  assert_eq(items.length(), 1)
  assert_eq(items[0].cwd(), "work/sub")
  assert_eq(items[0].env().get("A"), Some("1"))
  assert_eq(items[0].env().get("B"), Some("2"))
  assert_true(text.contains("\"cwd\":\"work/sub\""))
  let pos_a = text.find("\"A\":\"1\"")
  let pos_b = text.find("\"B\":\"2\"")
  match (pos_a, pos_b) {
    (Some(a), Some(b)) => assert_true(a < b)
    _ => fail("env keys missing")
  }
  // cwd "." 视为默认，不写键
  let dot = @model.reduce_plan_text(header, input, cwd=".")
  assert_true(!dot.contains("\"cwd\""))
}

///|
test "W106 / CS-111 expects_differ / stateful_plan_diverges 支持 strict" {
  let near_a = @json.parse("{\"exit\":0,\"v\":1.0}") catch {
    _ => fail("json a")
  }
  let near_b = @json.parse("{\"exit\":0,\"v\":1.0000000001}") catch {
    _ => fail("json b")
  }
  assert_false(@model.expects_differ(near_a, near_b))
  assert_true(@model.expects_differ(near_a, near_b, strict=true))
  assert_true(
    @model.expects_differ(near_a, near_b, tolerance=0.05, strict=true),
  )
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"s\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let line_a = "{\"t\":\"method\",\"id\":\"c9990\",\"input\":{\"handle\":\"h1\",\"method\":\"stats\",\"args\":[]},\"expect\":{\"ok\":{\"v\":1.0}}}"
  let line_b = "{\"t\":\"method\",\"id\":\"c9990\",\"input\":{\"handle\":\"h1\",\"method\":\"stats\",\"args\":[]},\"expect\":{\"ok\":{\"v\":1.0000000001}}}"
  let left_lines : Array[String] = [header, line_a]
  let right_lines : Array[String] = [header, line_b]
  assert_false(@model.stateful_plan_diverges(left_lines, right_lines))
  assert_true(
    @model.stateful_plan_diverges(left_lines, right_lines, strict=true),
  )
}
