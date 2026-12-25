///|
fn parsed_name(raw : String) -> String {
  match @model.DiffKind::parse(raw) {
    Some(kind) => kind.to_string()
    None => "<none>"
  }
}

///|
test "VR-04 差异类型往返解析一致" {
  let names : Array[String] = [
    "stdout", "stderr", "exit", "files", "http-status", "http-header", "http-body",
    "body-field", "missing", "extra", "error", "error-missing", "suspected-hardcode",
    "timeout", "build",
  ]
  assert_eq(names.length(), 15)
  for name in names {
    assert_eq(parsed_name(name), name)
  }
}

///|
test "VR-04 未列出的 kind 必须被拒" {
  assert_eq(parsed_name("panic"), "<none>")
  assert_eq(parsed_name(""), "<none>")
  assert_eq(parsed_name("Stdout"), "<none>")
}

///|
test "VR-14 直接 fail 的 kind 集合" {
  assert_true(@model.Exit.is_hard_failure())
  assert_true(@model.Missing.is_hard_failure())
  assert_true(@model.Extra.is_hard_failure())
  assert_true(@model.DiffKind::Error.is_hard_failure())
  assert_true(@model.ErrorMissing.is_hard_failure())
  assert_true(@model.Timeout.is_hard_failure())
  assert_false(@model.Stdout.is_hard_failure())
  assert_false(@model.BodyField.is_hard_failure())
  assert_false(@model.SuspectedHardcode.is_hard_failure())
  assert_false(@model.Build.is_hard_failure())
}
