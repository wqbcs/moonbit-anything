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
