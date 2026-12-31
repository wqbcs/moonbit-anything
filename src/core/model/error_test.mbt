///|
test "ER-04 错误到退出码的映射" {
  assert_eq(@model.error_usage("x").exit_code(), 2)
  assert_eq(@model.error_not_found("x").exit_code(), 2)
  assert_eq(
    @model.error_invalid_format("recording.jsonl", "第 3 行").exit_code(),
    4,
  )
  assert_eq(@model.error_io("x").exit_code(), 3)
  assert_eq(@model.error_toolchain("x").exit_code(), 3)
  assert_eq(@model.error_internal("x").exit_code(), 4)
  assert_eq(@model.error_contract("x").exit_code(), 4)
}

///|
test "ER-04 错误到 code 的映射" {
  assert_eq(@model.error_usage("x").code(), "usage")
  assert_eq(@model.error_not_found("x").code(), "not-found")
  assert_eq(@model.error_invalid_format("a", "b").code(), "invalid-format")
  assert_eq(@model.error_io("x").code(), "io")
  assert_eq(@model.error_toolchain("x").code(), "toolchain")
  assert_eq(@model.error_internal("x").code(), "internal")
  assert_eq(@model.error_contract("x").code(), "contract-mismatch")
}

///|
test "ER-09 InvalidFormat 消息包含位置与原因" {
  assert_eq(
    @model.error_invalid_format("recording.jsonl", "第 3 行非法").message(),
    "recording.jsonl: 第 3 行非法",
  )
}

///|
test "ER-08/W241 error_with_default_file 只补非路径 loc" {
  let filled = @model.error_with_default_file(
    @model.error_invalid_format("action", "第 2 行: 不是合法 JSON"),
    "unit/recording.jsonl",
  )
  assert_eq(filled.location(), "unit/recording.jsonl")
  assert_eq(
    filled.message(),
    "unit/recording.jsonl: 第 2 行: 不是合法 JSON",
  )
  let kept = @model.error_with_default_file(
    @model.error_invalid_format("unit/observed.jsonl", "第 5 行: x"),
    "unit/recording.jsonl",
  )
  assert_eq(kept.location(), "unit/observed.jsonl")
  assert_eq(
    @model.error_with_default_file(@model.error_io("x"), "f").code(),
    "io",
  )
}
