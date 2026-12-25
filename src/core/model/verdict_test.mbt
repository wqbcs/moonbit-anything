///|
test "VR-13 无差异且构建测试通过才 pass" {
  let none : Array[@model.DiffKind] = []
  assert_eq(@model.decide(none, true, true, true).to_string(), "pass")
  assert_eq(@model.decide(none, false, true, true).to_string(), "fail")
  assert_eq(@model.decide(none, true, false, true).to_string(), "fail")
}

///|
test "VR-14 硬失败 kind 直接 fail" {
  let diffs : Array[@model.DiffKind] = [@model.Stdout, @model.Exit]
  assert_eq(@model.decide(diffs, true, true, true).to_string(), "fail")
}

///|
test "VR-13 未豁免的普通差异也必须 fail" {
  let diffs : Array[@model.DiffKind] = [@model.Stdout, @model.BodyField]
  assert_eq(@model.decide(diffs, true, true, true).to_string(), "fail")
}

///|
test "VR-18 格式解析失败优先判 error" {
  let diffs : Array[@model.DiffKind] = [@model.Exit]
  assert_eq(@model.decide(diffs, true, true, false).to_string(), "error")
}

///|
test "VR-29 多 target 聚合取最差" {
  assert_eq(@model.worst(@model.Pass, @model.Pass).to_string(), "pass")
  assert_eq(@model.worst(@model.Pass, @model.Fail).to_string(), "fail")
  assert_eq(
    @model.worst(@model.Fail, @model.Verdict::Error).to_string(),
    "error",
  )
  assert_eq(
    @model.worst(@model.Verdict::Error, @model.Pass).to_string(),
    "error",
  )
}
