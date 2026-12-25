///|
test "CS-31 info_json 字段齐全：manifest 可空/对象、offline 布尔" {
  let empty = @model.info_json(
    moon="0.1.20261207",
    mbt_any="0.0.1",
    node="24.18.0",
    targets_supported=["js", "native"],
    manifest_json=Json::null(),
    offline=true,
  )
  let text = empty.stringify()
  assert_true(text.contains("\"moon\":\"0.1.20261207\""))
  assert_true(text.contains("\"targets_supported\":[\"js\",\"native\"]"))
  assert_true(text.contains("\"manifest\":null"))
  assert_true(text.contains("\"offline\":true"))
  let summary = @model.manifest_summary_json(
    "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20261207\"}}",
    "hello",
  ) catch {
    _ => Json::null()
  }
  let with_unit = @model.info_json(
    moon="m",
    mbt_any="b",
    node="n",
    targets_supported=["js"],
    manifest_json=summary,
    offline=false,
  )
  let with_text = with_unit.stringify()
  assert_true(
    with_text.contains("\"manifest\":{\"unit\":\"hello\",\"targets\":[\"js\"]}"),
  )
  assert_true(with_text.contains("\"offline\":false"))
}

///|
test "CS-31 offline_from_env：默认离线，0/false/no/off 关闭" {
  assert_true(@model.offline_from_env(None))
  assert_true(@model.offline_from_env(Some("1")))
  assert_true(@model.offline_from_env(Some("yes")))
  assert_true(!@model.offline_from_env(Some("0")))
  assert_true(!@model.offline_from_env(Some(" false ")))
  assert_true(!@model.offline_from_env(Some("NO")))
  assert_true(!@model.offline_from_env(Some("off")))
}

///|
test "CS-31 manifest_summary_json：unit 不一致或非法 manifest 报错（4）" {
  let text = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let code = try {
    ignore(@model.manifest_summary_json(text, "other"))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
  let bad_code = try {
    ignore(@model.manifest_summary_json("{", "hello"))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(bad_code, 4)
}
