///|
fn stateful_plan_fixture() -> String {
  (
    #|{"schema":"moonbit-anything/input-set@1","unit":"s","target":"js","items":[
    #| {"id":"c9011","kind":"stateful","op":"ctor","class":"TextStats","args":["\tx"]},
    #| {"id":"c9021","kind":"stateful","op":"method","handle":"h1","method":"add","args":["a.b.cx"]},
    #| {"id":"c9031","kind":"stateful","op":"method","handle":"h1","method":"stats","args":["x"]}
    #|]}
  )
}

///|
test "RD-12/RD-13/RD-15 stateful 归约助手：重编号计划、args 变换、drop-item、reduced JSON" {
  let actions = @model.parse_stateful_plan_actions(stateful_plan_fixture()) catch {
    _ => fail("fixture plan must parse")
  }
  assert_eq(actions.length(), 3)
  // 候选计划重新编号 c9990…，可被 stateful 计划解析器回读
  let plan = @model.stateful_reduce_plan_text(
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"s\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    actions,
  ) catch {
    _ => fail("candidate plan must build")
  }
  let reparsed = @model.parse_stateful_plan_actions(plan) catch {
    _ => fail("candidate plan must parse")
  }
  assert_eq(reparsed.length(), 3)
  assert_eq(reparsed[0].id(), "c9990")
  assert_eq(reparsed[1].id(), "c9991")
  assert_eq(reparsed[2].id(), "c9992")
  assert_eq(@model.stateful_reduce_item_args(reparsed[0]).length(), 1)
  // with_args：把第 2 项 args 清空
  let cleared = @model.stateful_reduce_with_args(actions, 2, [])
  assert_eq(@model.stateful_reduce_item_args(cleared[2]).length(), 0)
  assert_eq(@model.stateful_reduce_item_args(cleared[1]).length(), 1)
  assert_eq(@model.stateful_reduce_item_args(actions[2]).length(), 1)
  // drop-item：删第 2 项
  let dropped = @model.stateful_reduce_drop_item(actions, 1)
  assert_eq(dropped.length(), 2)
  assert_eq(dropped[1].kind(), "method")
  assert_true(
    @model.stateful_request_line(dropped[1]).contains("\"method\":\"stats\""),
  )
  // item JSON：仅功能字段（op/class|handle+method/args）
  guard @model.stateful_reduce_item_json(actions[0])
    is { "op": String(op0), "class": String(clazz0), "args": Array(args0), .. } else {
    fail("ctor item json")
  }
  assert_eq(op0, "ctor")
  assert_eq(clazz0, "TextStats")
  assert_eq(args0.length(), 1)
  guard @model.stateful_reduce_item_json(actions[2])
    is {
      "op": String(op2),
      "handle": String(h2),
      "method": String(m2),
      "args": Array(args2),
      ..
    } else {
    fail("method item json")
  }
  assert_eq(op2, "method")
  assert_eq(h2, "h1")
  assert_eq(m2, "stats")
  assert_eq(args2.length(), 1)
  // reduction@1 stateful 形状
  let steps : Array[(String, Array[@model.StatefulAction], Bool)] = [
    ("drop-item", dropped, true),
  ]
  let json = @model.stateful_reduction_json(
    unit="s",
    source_items=actions,
    reduced_items=dropped,
    diverges=true,
    confirmed=true,
    evaluations=4,
    budget=40,
    budget_exhausted=false,
    steps~,
  )
  guard json
    is {
      "schema": String(schema),
      "kind": String(kind),
      "unit": String(unit),
      "source": Object(source),
      "reduced": Object(reduced),
      "diverges": True,
      "confirmed": True,
      "evaluations": Number(evals, ..),
      "steps": Array(step_arr),
      ..
    } else {
    fail("reduction@1 stateful shape")
  }
  assert_eq(schema, "moonbit-anything/reduction@1")
  assert_eq(kind, "stateful")
  assert_eq(unit, "s")
  assert_eq(source.length(), 1)
  assert_eq(reduced.length(), 1)
  assert_eq(evals.to_int(), 4)
  assert_eq(step_arr.length(), 1)
  guard step_arr[0]
    is {
      "phase": String(phase),
      "candidate": Object(cand),
      "diverges": True,
      ..
    } else {
    fail("step shape")
  }
  assert_eq(phase, "drop-item")
  assert_eq(cand.length(), 1)
}

///|
test "RD-14 stateful 分歧判定与空候选边界" {
  let header =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"s","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
  let line = "{\"t\":\"method\",\"id\":\"c9991\",\"input\":{\"handle\":\"h1\",\"method\":\"stats\",\"args\":[]},\"expect\":{\"ok\":{\"words\":1,\"lines\":1}}}"
  let line_bad = "{\"t\":\"method\",\"id\":\"c9991\",\"input\":{\"handle\":\"h1\",\"method\":\"stats\",\"args\":[]},\"expect\":{\"ok\":{\"words\":1,\"lines\":2}}}"
  let same_left : Array[String] = [header, line]
  let bad_right : Array[String] = [header, line_bad]
  assert_false(@model.stateful_plan_diverges(same_left, same_left))
  assert_true(@model.stateful_plan_diverges(same_left, bad_right))
  assert_true(@model.stateful_plan_diverges(same_left, [header]))
  // 空候选计划 → InvalidFormat（4）
  let actions = @model.parse_stateful_plan_actions(stateful_plan_fixture()) catch {
    _ => fail("fixture plan must parse")
  }
  let empty : Array[@model.StatefulAction] = []
  let code = try {
    ignore(@model.stateful_reduce_plan_text(header, empty))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
  // 空候选缩减：drop-item 越界返回副本
  let untouched = @model.stateful_reduce_drop_item(actions, 9)
  assert_eq(untouched.length(), actions.length())
}
