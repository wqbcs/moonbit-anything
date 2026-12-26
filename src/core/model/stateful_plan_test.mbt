///|
test "RF-48 / DR-32 stateful 计划解析：ctor/method 项、args 透传、request 行复用 DR-20" {
  let plan =
    #|{"schema":"moonbit-anything/input-set@1","unit":"s","target":"js","items":[
    #| {"id":"c9001","kind":"stateful","op":"ctor","class":"TextStats","args":["\t"]},
    #| {"id":"c9002","kind":"stateful","op":"method","handle":"h1","method":"add","args":["a.b.c",1]},
    #| {"id":"c9003","kind":"stateful","op":"method","handle":"h1","method":"stats"}
    #|]}
  assert_true(@model.plan_is_stateful(plan))
  let actions = @model.parse_stateful_plan_actions(plan) catch {
    _ => fail("stateful plan must parse")
  }
  assert_eq(actions.length(), 3)
  assert_eq(actions[0].id(), "c9001")
  assert_eq(actions[0].kind(), "ctor")
  assert_true(
    @model.stateful_request_line(actions[0]).contains(
      "\"op\":\"ctor\",\"class\":\"TextStats\",\"args\":[\"\\t\"]",
    ),
  )
  assert_eq(actions[1].kind(), "method")
  assert_true(
    @model.stateful_request_line(actions[1]).contains(
      "\"op\":\"method\",\"handle\":\"h1\",\"method\":\"add\",\"args\":[\"a.b.c\",1]",
    ),
  )
  // 缺省 args → []
  assert_true(@model.stateful_request_line(actions[2]).contains("\"args\":[]"))
  // observed 行复用 observed_stateful_line（id/input/expect）
  let line = @model.observed_stateful_line(
    actions[2],
    @model.stateful_err_expect("unknown-method"),
  )
  assert_true(line.contains("\"t\":\"method\""))
  assert_true(line.contains("\"id\":\"c9003\""))
  assert_true(line.contains("\"err\":\"unknown-method\""))
}

///|
test "RF-48 stateful 计划非法输入一律 InvalidFormat（4）" {
  let header =
    #|{"schema":"moonbit-anything/input-set@1","unit":"s","target":"js",
  let cases : Array[(String, String)] = [
    ("{\"items\":[]}", "items 不能为空"),
    ("{\"items\":[{\"id\":\"c9001\",\"kind\":\"argv\"}]}", "kind=stateful"),
    (
      "{\"items\":[{\"id\":\"c9001\",\"kind\":\"stateful\"}]}", "op 必须是 ctor 或 method",
    ),
    (
      "{\"items\":[{\"id\":\"c9001\",\"kind\":\"stateful\",\"op\":\"ctor\"}]}", "ctor.class 缺失",
    ),
    (
      "{\"items\":[{\"id\":\"c9001\",\"kind\":\"stateful\",\"op\":\"ctor\",\"class\":\" \"}]}",
      "ctor.class 不能为空",
    ),
    (
      "{\"items\":[{\"id\":\"c9001\",\"kind\":\"stateful\",\"op\":\"method\",\"handle\":\"h1\"}]}",
      "method.method 缺失",
    ),
    (
      "{\"items\":[{\"id\":\"c9001\",\"kind\":\"stateful\",\"op\":\"method\",\"method\":\"m\"}]}",
      "method.handle 缺失",
    ),
    (
      "{\"items\":[{\"id\":\"c9001\",\"kind\":\"stateful\",\"op\":\"ctor\",\"class\":\"T\",\"args\":\"x\"}]}",
      "args 必须是数组",
    ),
    (
      "{\"items\":[{\"id\":\"c01\",\"kind\":\"stateful\",\"op\":\"ctor\",\"class\":\"T\"}]}",
      "id 不满足 RF-10",
    ),
    (
      "{\"items\":[{\"id\":\"c9001\",\"kind\":\"stateful\",\"op\":\"ctor\",\"class\":\"T\"},{\"id\":\"c9002\",\"kind\":\"http\",\"method\":\"GET\",\"url\":\"x\"}]}",
      "kind=stateful",
    ),
    (
      "{\"items\":[{\"id\":\"c9001\",\"kind\":\"stateful\",\"op\":\"ctor\",\"class\":5}]}",
      "ctor.class 必须是字符串",
    ),
  ]
  for case in cases {
    let text = header + case.0[1:].to_owned()
    let msg = try {
      ignore(@model.parse_stateful_plan_actions(text))
      "<no-error>"
    } catch {
      err => {
        assert_eq(err.exit_code(), 4)
        err.message()
      }
    }
    assert_true(msg.contains(case.1))
  }
  assert_true(
    !(@model.plan_is_stateful(
      header + "\"items\":[{\"id\":\"c9001\",\"kind\":\"argv\",\"argv\":[]}]}",
    ) catch {
      _ => true
    }),
  )
}

///|
test "RF-48 diff_recordings(validate_handles=false) 允许两侧都是状态观测（ctor 可失败）" {
  let header =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"s","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
  let line =
    #|{"t":"ctor","id":"c9010","input":{"class":"T__fuzz__","args":[]},"expect":{"err":"unknown-class"}}
  let left : Array[String] = [header, line]
  let right : Array[String] = [header, line]
  let diffs = @model.diff_recordings(left, right, validate_handles=false) catch {
    _ => fail("validate_handles=false 必须接受失败 ctor 的观测")
  }
  assert_eq(diffs.length(), 0)
  // 默认模式仍要求录制侧 ctor 建立 handle（RF-28）
  let code = try {
    ignore(@model.diff_recordings(left, right))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
}
