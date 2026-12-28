///|
test "CS-189 数值选项解析：缺省与合法值" {
  assert_eq(@model.resolve_timeout(None), 30000)
  assert_eq(@model.resolve_timeout(Some("5000")), 5000)
  assert_eq(@model.resolve_budget(None), 50)
  assert_eq(@model.resolve_budget(Some("20")), 20)
  assert_eq(@model.resolve_repeat(None), 3)
  assert_eq(@model.resolve_repeat(Some("100")), 100)
  assert_eq(@model.resolve_per_input(None), 3)
  assert_eq(@model.resolve_per_input(Some("4")), 4)
}

///|
test "CS-189 数值选项解析：非法值 Usage 2 且消息不变" {
  for raw in ["0", "-1", "abc", "1.5"] {
    let (code, message) = try {
      let _ = @model.resolve_timeout(Some(raw))
      (0, "")
    } catch {
      err => (err.exit_code(), err.message())
    }
    assert_eq(code, 2)
    assert_eq(message, "--timeout 需要正整数（毫秒）")
  }
  for raw in ["0", "-2", "abc"] {
    let (code, message) = try {
      let _ = @model.resolve_budget(Some(raw))
      (0, "")
    } catch {
      err => (err.exit_code(), err.message())
    }
    assert_eq(code, 2)
    assert_eq(message, "--budget 需要正整数")
  }
  for raw in ["0", "101", "abc"] {
    let (code, message) = try {
      let _ = @model.resolve_repeat(Some(raw))
      (0, "")
    } catch {
      err => (err.exit_code(), err.message())
    }
    assert_eq(code, 2)
    assert_eq(message, "--repeat 需要正整数（1..100）")
  }
  for raw in ["0", "-1", "abc"] {
    let (code, message) = try {
      let _ = @model.resolve_per_input(Some(raw))
      (0, "")
    } catch {
      err => (err.exit_code(), err.message())
    }
    assert_eq(code, 2)
    assert_eq(message, "--per-input 需要正整数，实际: \{raw}")
  }
}
