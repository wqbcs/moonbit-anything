///|
fn ro_parse(argv : Array[String]) -> @model.ParsedArgs {
  @model.parse_args(argv) catch {
    _ => @model.ParsedArgs::new(@model.Command::Unknown, Map([]), [])
  }
}

///|
test "CS-185 resolve_record_options 缺省值与 CLI 覆盖" {
  let defaults = @model.resolve_record_options(ro_parse(["record", "u"]), None) catch {
    _ => fail("resolve_record_options defaults failed")
  }
  assert_eq(defaults.watch_files(), [])
  assert_eq(defaults.clock(), "2026-01-01T00:00:00Z")
  assert_eq(defaults.nondeterministic(), [])
  assert_true(defaults.port() is None)
  assert_true(defaults.port_target() is None)
  assert_true(defaults.created_at() is None)
  assert_true(defaults.bridge_json() is None)
  assert_true(defaults.input_source_json() is None)
  let overridden = @model.resolve_record_options(
    ro_parse([
      "record", "u", "--watch-files", "dist/**,*.txt", "--nondeterministic", "memory,time",
      "--pin-clock", "2026-02-03T04:05:06Z",
    ]),
    None,
  ) catch {
    _ => fail("resolve_record_options overrides failed")
  }
  assert_eq(overridden.watch_files(), ["dist/**", "*.txt"])
  assert_eq(overridden.clock(), "2026-02-03T04:05:06Z")
  assert_eq(overridden.nondeterministic(), ["time", "memory"])
}

///|
test "CS-185 resolve_record_options 重录保留既有 manifest 字段" {
  let manifest_text = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"u\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[\"dist/**\"],\"port\":\"port\",\"port_target\":\"native\",\"created_at\":\"2026-01-01T00:00:00Z\",\"nondeterministic\":[\"time\"],\"bridge\":{\"ir\":\"bridge-ir.json\",\"lang\":\"js\"},\"input_source\":{\"kind\":\"tests\",\"spec\":\"seed/tests.jsonl\"},\"toolchain\":{\"moon\":\"0.1.20261218\"}}"
  let manifest = @model.parse_manifest(manifest_text, "u") catch {
    _ => fail("parse_manifest failed")
  }
  let preserved = @model.resolve_record_options(
    ro_parse(["record", "u"]),
    Some(manifest),
  ) catch {
    _ => fail("resolve_record_options preserved failed")
  }
  assert_eq(preserved.watch_files(), ["dist/**"])
  assert_eq(preserved.nondeterministic(), ["time"])
  assert_eq(preserved.port(), Some("port"))
  assert_eq(preserved.port_target(), Some("native"))
  assert_true(preserved.created_at() is Some(_))
  assert_true(preserved.bridge_json() is Some(_))
  assert_true(preserved.input_source_json() is Some(_))
}

///|
test "CS-185 resolve_record_options 校验 pin-clock/nondeterministic/watch-files" {
  let cases : Array[Array[String]] = [
    ["record", "u", "--pin-clock", "abc"],
    ["record", "u", "--nondeterministic", "bogus"],
    ["record", "u", "--watch-files", ""],
  ]
  for argv in cases {
    let code = try {
      let _ = @model.resolve_record_options(ro_parse(argv), None)
      0
    } catch {
      err => err.exit_code()
    }
    assert_eq(code, 2)
  }
}
