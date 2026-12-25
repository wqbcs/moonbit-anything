///|
test "TS-13 真实成功构建输出 → ok" {
  let out = @model.parse_build_output(@model.fixture_build_ok())
  assert_true(out.ok())
  assert_eq(out.first_error(), "")
}

///|
test "TS-13 真实失败构建输出 → 失败并给出首条错误" {
  let out = @model.parse_build_output(@model.fixture_build_fail())
  assert_false(out.ok())
  assert_true(out.first_error().contains("Failed with"))
}

///|
test "TS-13 真实测试汇总（全过）" {
  let out = @model.parse_test_output(@model.fixture_test_ok())
  assert_eq(out.total(), 127)
  assert_eq(out.passed(), 127)
  assert_true(out.ok())
}

///|
test "TS-13 测试汇总（有失败）→ ok=false" {
  let out = @model.parse_test_output(@model.fixture_test_fail())
  assert_eq(out.failed(), 1)
  assert_false(out.ok())
}
