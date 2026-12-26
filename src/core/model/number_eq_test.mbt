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

///|
test "CS-42 --float-tolerance：解析、相对/绝对容差与 strict 优先级、diff_recordings 透传" {
  assert_eq(@model.resolve_float_tolerance(None), 1.0e-9)
  assert_eq(@model.resolve_float_tolerance(Some("0.01")), 0.01)
  let bad = try {
    ignore(@model.resolve_float_tolerance(Some("0")))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(bad, 2)
  let bad2 = try {
    ignore(@model.resolve_float_tolerance(Some("abc")))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(bad2, 2)
  let bad3 = try {
    ignore(@model.resolve_float_tolerance(Some("-1e-9")))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(bad3, 2)
  assert_true(@model.numbers_equal(1.0, 1.01, tolerance=0.05))
  assert_false(@model.numbers_equal(1.0, 1.1, tolerance=0.05))
  assert_true(@model.numbers_equal(0.0, 0.01, tolerance=0.05))
  assert_false(@model.numbers_equal(1.0, 1.01, strict=true, tolerance=0.05))
  let header =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"u","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
  let expected : Array[String] = [
    header, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"\",\"stderr\":\"\",\"n\":1.0}}",
  ]
  let observed : Array[String] = [
    header, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"\",\"stderr\":\"\",\"n\":1.01}}",
  ]
  let d_default = @model.diff_recordings(expected, observed) catch {
    _ => fail("diff_recordings failed")
  }
  assert_true(d_default.length() > 0)
  let d_loose = @model.diff_recordings(expected, observed, tolerance=0.05) catch {
    _ => fail("diff_recordings failed")
  }
  assert_eq(d_loose.length(), 0)
}
