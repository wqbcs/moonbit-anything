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
