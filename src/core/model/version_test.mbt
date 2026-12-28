///|
test "CS-10/BR-17 解析 moon version 首行" {
  let output = "moon 0.1.20261207 (454d7df 2026-12-07) C:\\Users\\x\\moon.exe\nmoonc v1.0.0-rc2 (2026-12-04)\n"
  assert_eq(@model.parse_moon_version(output), "0.1.20261207")
  // 前导空行可跳过
  assert_eq(@model.parse_moon_version("\n\nmoon 1.2.3 x\n"), "1.2.3")
}

///|
test "CS-10/BR-17 解析失败返回空串（不伪造）" {
  assert_eq(@model.parse_moon_version(""), "")
  assert_eq(@model.parse_moon_version("moonc v0.10.3"), "")
  assert_eq(@model.parse_moon_version("moon not-a-version"), "")
  assert_eq(@model.parse_moon_version("   \n"), "")
}

///|
test "BR-17 解析 node --version 输出" {
  assert_eq(@model.parse_node_version("v24.18.0\n"), "24.18.0")
  assert_eq(@model.parse_node_version("22.1.0"), "22.1.0")
  assert_eq(@model.parse_node_version("v"), "")
  assert_eq(@model.parse_node_version(""), "")
  assert_eq(@model.parse_node_version("garbage"), "")
}

///|
test "ADR-0012 环境变量覆盖优先于探测值，失败回落 unknown" {
  assert_eq(
    @model.resolve_moon_version(Some(" 0.9.9-test "), "0.1.1"),
    "0.9.9-test",
  )
  assert_eq(@model.resolve_moon_version(Some(""), "0.1.1"), "0.1.1")
  assert_eq(@model.resolve_moon_version(Some("   "), "0.1.1"), "0.1.1")
  assert_eq(@model.resolve_moon_version(None, "0.1.1"), "0.1.1")
  assert_eq(@model.resolve_moon_version(None, ""), "unknown")
}

///|
test "W161 / CS-166：mbt_any_version 为报告/诊断/doctor 的唯一版本来源" {
  assert_eq(@model.mbt_any_version(), "0.0.1")
}
