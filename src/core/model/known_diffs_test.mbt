///|
test "VR-09/VR-11 known-diffs 解析为可豁免条目" {
  let text = "# 注释\n{\"case_id\":\"c0001\",\"kind\":\"stdout\",\"reason\":\"版本号\",\"reviewer\":\"alice\"}\n"
  let (exemptions, skips) = @model.parse_known_diffs(text) catch {
    _ => ([], [])
  }
  assert_eq(exemptions.length(), 1)
  assert_eq(exemptions[0].case_id(), "c0001")
  assert_eq(skips.length(), 0)
}

///|
test "VR-28 skip 条目进入 skips 而不是 exemptions" {
  let text = "{\"case_id\":\"c0002\",\"skip\":true,\"reason\":\"driver-skip\"}\n"
  let (exemptions, skips) = @model.parse_known_diffs(text) catch {
    _ => ([], [])
  }
  assert_eq(exemptions.length(), 0)
  assert_eq(skips.length(), 1)
  assert_eq(skips[0].0, "c0002")
  assert_eq(skips[0].1, "driver-skip")
}

///|
test "VR-11 缺 reviewer 必须被拒" {
  let text = "{\"case_id\":\"c0001\",\"kind\":\"stdout\",\"reason\":\"x\"}\n"
  let status = try {
    let _ = @model.parse_known_diffs(text)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "未知 kind 必须被拒" {
  let text = "{\"case_id\":\"c0001\",\"kind\":\"panic\",\"reason\":\"x\",\"reviewer\":\"alice\"}\n"
  let status = try {
    let _ = @model.parse_known_diffs(text)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}
