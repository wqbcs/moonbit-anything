///|
fn observed_text() -> String {
  let nl_text = @model.nl()
  "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}" +
  nl_text +
  "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\",\"stderr\":\"\"}}" +
  nl_text
}

///|
test "record 生成 recording 与 manifest 且可被 parse 校验" {
  let watches : Array[String] = []
  let files = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20260703",
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  let recording = files.recording_text()
  assert_true(recording.contains("\"schema\":\"moonbit-anything/recording@1\""))
  assert_true(recording.contains("\"t\":\"call\""))
  let manifest = files.manifest_text()
  assert_true(manifest.contains("\"schema\":\"moonbit-anything/manifest@1\""))
  assert_true(manifest.contains("\"js\":\"recording.jsonl\""))
  // 生成的清单必须通过自身校验
  let parsed_manifest = @model.parse_manifest(manifest, "hello") catch {
    _ => @model.Manifest::new("", [], Map([]), [], "")
  }
  assert_eq(parsed_manifest.unit(), "hello")
}

///|
test "record 的 unit 与观测不一致必须报错" {
  let watches : Array[String] = []
  let status = try {
    let _ = @model.record_from_observed(
      observed_text(),
      unit="other",
      entry_path="dist/hello.js",
      watch_files=watches,
      moon_version="0.1.20260703",
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}
