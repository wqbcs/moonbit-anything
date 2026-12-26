///|
test "cli-surface §1 unit 目录默认值与 --root 覆盖" {
  assert_eq(@model.default_unit_dir(None, "hello"), ".mbt-anything/units/hello")
  assert_eq(
    @model.default_unit_dir(Some(""), "hello"),
    ".mbt-anything/units/hello",
  )
  assert_eq(
    @model.default_unit_dir(Some("   "), "hello"),
    ".mbt-anything/units/hello",
  )
  assert_eq(
    @model.default_unit_dir(Some("."), "hello"),
    ".mbt-anything/units/hello",
  )
  assert_eq(
    @model.default_unit_dir(Some("/work/"), "hello"),
    "/work/.mbt-anything/units/hello",
  )
  assert_eq(
    @model.default_unit_dir(Some("/work"), "hello"),
    "/work/.mbt-anything/units/hello",
  )
  assert_eq(
    @model.default_unit_dir(Some("/"), "hello"),
    "/.mbt-anything/units/hello",
  )
}

///|
test "CS-23 resolve_port_dir：--port 优先于 manifest.port，空白视为未声明" {
  assert_eq(
    @model.resolve_port_dir(Some("flag-port"), Some("manifest-port")),
    Some("flag-port"),
  )
  assert_eq(
    @model.resolve_port_dir(None, Some("manifest-port")),
    Some("manifest-port"),
  )
  assert_eq(@model.resolve_port_dir(None, None), None)
  assert_eq(
    @model.resolve_port_dir(Some("   "), Some("manifest-port")),
    Some("manifest-port"),
  )
  assert_eq(@model.resolve_port_dir(None, Some("")), None)
  assert_eq(@model.resolve_port_dir(Some(""), None), None)
}

///|
test "CS-49 resolve_port_target / port_target_note" {
  assert_eq(@model.resolve_port_target(Some("native"), "js"), "native")
  assert_eq(@model.resolve_port_target(None, "js"), "js")
  assert_eq(@model.resolve_port_target(Some("   "), "js"), "js")
  assert_eq(@model.resolve_port_target(Some("native"), "native"), "native")
  assert_eq(
    @model.port_target_note("js", "native"),
    Some(
      "端口构建/测试：在 target=native 上执行（manifest.port_target）；未在裁决 target=js 上构建/测试端口包",
    ),
  )
  assert_eq(@model.port_target_note("native", "native"), None)
}
