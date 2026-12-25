///|
test "VR-23 -0 与 0 视为相等" {
  assert_true(@model.numbers_equal(0.0, -0.0))
  assert_true(@model.numbers_equal(-0.0, 0.0, strict=true))
}

///|
test "VR-23 NaN 只与 NaN 相等" {
  let nan = @double.not_a_number
  assert_true(@model.numbers_equal(nan, nan))
  let nan = @double.not_a_number
  assert_false(@model.numbers_equal(nan, 1.0))
  let nan = @double.not_a_number
  assert_false(@model.numbers_equal(1.0, nan))
}

///|
test "VR-23 默认相对误差 1e-9" {
  assert_true(@model.numbers_equal(1.0, 1.0 + 1.0e-12))
  assert_false(@model.numbers_equal(1.0, 1.001))
  assert_false(@model.numbers_equal(1.0, 1.001, strict=false))
  assert_false(@model.numbers_equal(1.0, 1.0 + 1.0e-12, strict=true))
}

///|
test "VR-23 大数按相对误差而非绝对误差" {
  // 1e12 与 1e12+1 的相对误差是 1e-12，小于 1e-9
  assert_true(@model.numbers_equal(1.0e12, 1.0e12 + 1.0))
}
