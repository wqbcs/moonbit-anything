///|
fn nl_text() -> String {
  match (10).to_char() {
    Some(ch) => String::from_array([ch])
    None => ""
  }
}

///|
test "成功输出判定为 ok" {
  let out = @model.parse_build_output(
    "Finished. moon: ran 2 tasks, now up to date\n",
  )
  assert_true(out.ok())
  assert_eq(out.first_error(), "")
}

///|
test "编译失败输出：ok=false 且取首条 Error 行" {
  let text = "Warning: [0020]\nError: [4018] Type mismatch\nFailed with 0 warnings, 1 errors.\n"
  let out = @model.parse_build_output(text)
  assert_false(out.ok())
  assert_true(out.first_error().contains("Type mismatch"))
}

///|
test "只有 Failed with 时也要能报错" {
  let out = @model.parse_build_output("Failed with 2 warnings, 3 errors.\n")
  assert_false(out.ok())
  assert_true(out.first_error().contains("Failed with"))
}

///|
test "无法识别的输出必须判为失败（不得默认成功）" {
  let out = @model.parse_build_output("something unexpected\n")
  assert_false(out.ok())
  assert_true(out.first_error().contains("unknown"))
}

///|
test "测试汇总解析：全部通过" {
  let out = @model.parse_test_output(
    "Total tests: 41, passed: 41, failed: 0.\n",
  )
  assert_eq(out.total(), 41)
  assert_eq(out.failed(), 0)
  assert_true(out.ok())
}

///|
test "测试汇总解析：有失败则 ok=false" {
  let out = @model.parse_test_output(
    "Total tests: 41, passed: 40, failed: 1.\n",
  )
  assert_false(out.ok())
}

///|
test "没有汇总行时不得算通过" {
  let out = @model.parse_test_output("no tests here\n")
  assert_eq(out.total(), 0)
  assert_false(out.ok())
}

///|
test "多包汇总必须累加而不是取最后一条" {
  let text = "Total tests: 5, passed: 4, failed: 1." +
    nl_text() +
    "Total tests: 10, passed: 10, failed: 0." +
    nl_text()
  let out = @model.parse_test_output(text)
  assert_eq(out.total(), 15)
  assert_eq(out.failed(), 1)
  assert_false(out.ok())
}

///|
test "passed+failed 与 total 不自洽时判失败" {
  let out = @model.parse_test_output(
    "Total tests: 3, passed: 0, failed: 0." + nl_text(),
  )
  assert_false(out.ok())
}
