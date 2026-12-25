///|
test "compare_action_ids 按数值排序而非字典序" {
  assert_true(@model.compare_action_ids("c0009", "c0010") < 0)
  assert_true(@model.compare_action_ids("c0010", "c0100") < 0)
  assert_true(@model.compare_action_ids("c0100", "c1000") < 0)
  assert_eq(@model.compare_action_ids("c0001", "c0001"), 0)
}

///|
test "compare_action_ids 忽略前导零" {
  assert_eq(@model.compare_action_ids("c0001", "c00001"), 0)
}

///|
test "compare_action_ids 支持超长 id（不溢出）" {
  assert_true(
    @model.compare_action_ids("c99999999999999999999", "c100000000000000000000") <
    0,
  )
}
