///|
test "CS-194 setup_manifest_text 生成可被 parse_manifest 接受的骨架" {
  let text = @model.setup_manifest_text(
    unit="demo",
    target="js",
    entry="dist/demo.js",
    moon_version="0.1.0",
  )
  assert_true(!text.contains("\n"))
  let manifest = @model.parse_manifest(text, "demo")
  assert_eq(manifest.unit(), "demo")
  assert_eq(manifest.targets(), ["js"])
  assert_eq(manifest.recording_for("js"), Some("recording.jsonl"))
  assert_eq(manifest.watch_files().length(), 0)
  assert_eq(manifest.moon_version(), "0.1.0")
  let native = @model.parse_manifest(
    @model.setup_manifest_text(
      unit="demo",
      target="native",
      entry="dist/demo",
      moon_version="0.1.0",
    ),
    "demo",
  )
  assert_eq(native.targets(), ["native"])
  assert_eq(native.recording_for("native"), Some("recording.jsonl"))
}

///|
test "CS-194 resolve_setup_target 与 setup_report_json" {
  assert_eq(@model.resolve_setup_target(None), "js")
  assert_eq(@model.resolve_setup_target(Some("native")), "native")
  assert_eq(@model.resolve_setup_target(Some(" js ")), "js")
  for bad in ["all", "wasm-gc", "nope"] {
    let (code, message) = try {
      let _ = @model.resolve_setup_target(Some(bad))
      (0, "")
    } catch {
      err => (err.exit_code(), err.message())
    }
    assert_eq(code, 2)
    assert_true(message.contains("setup 的 --target 仅支持 js/native"))
  }
  let report = @model.setup_report_json(
    unit="demo",
    dir="units/demo",
    target="js",
    entry="dist/demo.js",
    written=["units/demo/manifest.json"],
  )
  match report {
    Object(root) => {
      match root.get("schema") {
        Some(String(text)) => assert_eq(text, "moonbit-anything/setup@1")
        _ => assert_true(false)
      }
      match root.get("files") {
        Some(Array(items)) => assert_eq(items.length(), 1)
        _ => assert_true(false)
      }
    }
    _ => assert_true(false)
  }
}

///|
test "W204 / RF-54 setup_session_text 生成可被 parse_session_manifest 接受的模板" {
  let text = @model.setup_session_text(
    unit="demo",
    target="native",
    entry="dist/demo",
  )
  let session = @model.parse_session_manifest(text, "demo")
  assert_eq(session.unit(), "demo")
  assert_eq(session.target(), "native")
  assert_eq(session.entries().length(), 1)
  assert_eq(session.entries()[0].name(), "main")
  assert_eq(session.entries()[0].kind(), "exec")
  assert_eq(session.entries()[0].path(), "dist/demo")
  assert_eq(session.watch_files().length(), 0)
  assert_eq(session.clock(), "2026-01-01T00:00:00Z")
}
