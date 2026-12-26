///|
fn manifest_text(targets : String, recordings : String) -> String {
  "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{\"kind\":\"exec\",\"path\":\"dist/hello.js\"},\"targets\":" +
  targets +
  ",\"recordings\":" +
  recordings +
  ",\"watch_files\":[\"dist/**\"],\"toolchain\":{\"moon\":\"0.1.20260703\"}}"
}

///|
test "MF-05…MF-10 合法 manifest 解析成功" {
  let text = manifest_text("[\"js\"]", "{\"js\":\"recording.jsonl\"}")
  let manifest = @model.parse_manifest(text, "hello") catch {
    _ => @model.Manifest::new("", [], Map([]), [], "")
  }
  assert_eq(manifest.unit(), "hello")
  assert_eq(manifest.targets().length(), 1)
  match manifest.recording_for("js") {
    Some(file) => assert_eq(file, "recording.jsonl")
    None => assert_true(false)
  }
  assert_eq(manifest.watch_files().length(), 1)
  assert_eq(manifest.moon_version(), "0.1.20260703")
}

///|
test "MF-06 unit 与目录名不一致必须被拒" {
  let text = manifest_text("[\"js\"]", "{\"js\":\"recording.jsonl\"}")
  let status = try {
    let _ = @model.parse_manifest(text, "other")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "MF-07 targets 与 recordings 不一致必须被拒" {
  let text = manifest_text(
    "[\"js\",\"native\"]", "{\"js\":\"recording.jsonl\"}",
  )
  let status = try {
    let _ = @model.parse_manifest(text, "hello")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "manifest schema 不匹配必须被拒" {
  let text = "{\"schema\":\"moonbit-anything/manifest@2\",\"unit\":\"hello\",\"targets\":[],\"recordings\":{},\"toolchain\":{\"moon\":\"x\"}}"
  let status = try {
    let _ = @model.parse_manifest(text, "hello")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "MF-18 可选 port_target 字段解析与取值校验" {
  let base = manifest_text("[\"js\"]", "{\"js\":\"recording.jsonl\"}")
  assert_eq(@model.parse_manifest(base, "hello").port_target(), None)
  let prefix = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[]"
  let suffix = ",\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let with_target = prefix +
    ",\"port\":\"port\",\"port_target\":\"native\"" +
    suffix
  let parsed = @model.parse_manifest(with_target, "hello")
  assert_eq(parsed.port(), Some("port"))
  assert_eq(parsed.port_target(), Some("native"))
  let blank = prefix + ",\"port_target\":\"  \"" + suffix
  assert_eq(@model.parse_manifest(blank, "hello").port_target(), None)
  for tail in [",\"port_target\":\"wasm-gc\"", ",\"port_target\":123"] {
    let code = try {
      let _ = @model.parse_manifest(prefix + tail + suffix, "hello")
      0
    } catch {
      err => err.exit_code()
    }
    assert_eq(code, 4)
  }
}

///|
test "MF-16 可选 port 字段解析与类型校验" {
  let base = manifest_text("[\"js\"]", "{\"js\":\"recording.jsonl\"}")
  let without = @model.parse_manifest(base, "hello")
  assert_eq(without.port(), None)
  let with_port = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{\"kind\":\"exec\",\"path\":\"dist/hello.js\"},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"port\":\"port\",\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let parsed = @model.parse_manifest(with_port, "hello")
  assert_eq(parsed.port(), Some("port"))
  let blank = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"port\":\"  \",\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  assert_eq(@model.parse_manifest(blank, "hello").port(), None)
  let bad = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"port\":123,\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let code = try {
    let _ = @model.parse_manifest(bad, "hello")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
}

///|
test "MF-13 可选 nondeterministic 字段解析与类型校验" {
  let base = manifest_text("[\"js\"]", "{\"js\":\"recording.jsonl\"}")
  assert_eq(@model.parse_manifest(base, "hello").nondeterministic().length(), 0)
  let prefix = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[]"
  let suffix = ",\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let with_dims = prefix +
    ",\"nondeterministic\":[\"time\",\"elapsed\"]" +
    suffix
  assert_eq(@model.parse_manifest(with_dims, "hello").nondeterministic(), [
    "time", "elapsed",
  ])
  for tail in [",\"nondeterministic\":\"time\"", ",\"nondeterministic\":[1]"] {
    let code = try {
      let _ = @model.parse_manifest(prefix + tail + suffix, "hello")
      0
    } catch {
      err => err.exit_code()
    }
    assert_eq(code, 4)
  }
}

///|
test "RF-33 / CS-55：manifest 读取容忍 UTF-8 BOM" {
  let bom_char = match (0xFEFF).to_char() {
    Some(ch) => ch
    None => fail("no BOM char")
  }
  let bom = String::from_array([bom_char])
  let text = bom + manifest_text("[\"js\"]", "{\"js\":\"recording.jsonl\"}")
  let parsed = @model.parse_manifest(text, "hello") catch {
    _ => fail("parse_manifest failed")
  }
  assert_eq(parsed.unit(), "hello")
}

///|
test "W46 / MF-05/10/12：entry 必填；input_source 与 bridge 形状校验" {
  let no_entry = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let code_of = fn(text : String) -> Int32 {
    let code = try {
      let _ = @model.parse_manifest(text, "hello")
      0
    } catch {
      err => err.exit_code()
    }
    code
  }
  assert_eq(code_of(no_entry), 4)
  let prefix = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[]"
  let suffix = ",\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  assert_eq(
    code_of(
      prefix +
      ",\"input_source\":{\"kind\":\"tests\",\"spec\":\"test/**/*.js\"}" +
      suffix,
    ),
    0,
  )
  assert_eq(
    code_of(prefix + ",\"input_source\":{\"kind\":\"tests\"}" + suffix),
    4,
  )
  assert_eq(
    code_of(prefix + ",\"input_source\":{\"kind\":\"bogus\"}" + suffix),
    4,
  )
  assert_eq(
    code_of(prefix + ",\"bridge\":{\"ir\":\"bridge-ir.json\"}" + suffix),
    0,
  )
  assert_eq(code_of(prefix + ",\"bridge\":{\"ir\":\"\"}" + suffix), 4)
  assert_eq(code_of(prefix + ",\"bridge\":\"x\"" + suffix), 4)
}

///|
test "W48 / MF-12：bridge.ir 访问器与文件存在性校验" {
  let base = manifest_text("[\"js\"]", "{\"js\":\"recording.jsonl\"}")
  let without = @model.parse_manifest(base, "hello")
  assert_eq(without.bridge_ir(), None)
  let prefix = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[]"
  let suffix = ",\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let with_bridge = prefix +
    ",\"bridge\":{\"ir\":\"bridge-ir.json\",\"lang\":\"js\"}" +
    suffix
  let parsed = @model.parse_manifest(with_bridge, "hello")
  assert_eq(parsed.bridge_ir(), Some("bridge-ir.json"))
  let files : Map[String, String] = { "u/bridge-ir.json": "{}" }
  let fs = @model.FileSystem::memory(files)
  let ok = try {
    @model.validate_bridge_ir(fs, "u", parsed)
    true
  } catch {
    _ => false
  }
  assert_true(ok)
  let ok_slash = try {
    @model.validate_bridge_ir(fs, "u/", parsed)
    true
  } catch {
    _ => false
  }
  assert_true(ok_slash)
  let empty : Map[String, String] = Map([])
  let missing_fs = @model.FileSystem::memory(empty)
  let code = try {
    @model.validate_bridge_ir(missing_fs, "u", parsed)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
}

///|
test "W48 / MF-14：updated_at 可选字段解析与类型校验" {
  let base = manifest_text("[\"js\"]", "{\"js\":\"recording.jsonl\"}")
  assert_eq(@model.parse_manifest(base, "hello").updated_at(), None)
  let prefix = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[]"
  let suffix = ",\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let with_ts = prefix + ",\"updated_at\":\"2026-12-25T01:02:03Z\"" + suffix
  assert_eq(
    @model.parse_manifest(with_ts, "hello").updated_at(),
    Some("2026-12-25T01:02:03Z"),
  )
  for tail in [",\"updated_at\":123", ",\"updated_at\":\"  \""] {
    let code = try {
      let _ = @model.parse_manifest(prefix + tail + suffix, "hello")
      0
    } catch {
      err => err.exit_code()
    }
    assert_eq(code, 4)
  }
}

///|
test "W52 / MF-14：created_at 可选字段解析与类型校验" {
  let base = manifest_text("[\"js\"]", "{\"js\":\"recording.jsonl\"}")
  assert_eq(@model.parse_manifest(base, "hello").created_at(), None)
  let prefix = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[]"
  let suffix = ",\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let with_ts = prefix + ",\"created_at\":\"2026-01-01T00:00:00Z\"" + suffix
  assert_eq(
    @model.parse_manifest(with_ts, "hello").created_at(),
    Some("2026-01-01T00:00:00Z"),
  )
  for tail in [",\"created_at\":123", ",\"created_at\":\"  \""] {
    let code = try {
      let _ = @model.parse_manifest(prefix + tail + suffix, "hello")
      0
    } catch {
      err => err.exit_code()
    }
    assert_eq(code, 4)
  }
}

///|
test "W52 / MF-12：manifest_with_bridge 写入 bridge 并保留其它字段" {
  let text = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"port\":\"port\",\"updated_at\":\"2026-01-02T00:00:00Z\",\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let updated = @model.manifest_with_bridge(text, "bridge-ir.json", "js") catch {
    _ => fail("manifest_with_bridge failed")
  }
  let parsed = @model.parse_manifest(updated, "hello") catch {
    _ => fail("parse_manifest failed")
  }
  assert_eq(parsed.bridge_ir(), Some("bridge-ir.json"))
  assert_eq(parsed.port(), Some("port"))
  assert_eq(parsed.updated_at(), Some("2026-01-02T00:00:00Z"))
  assert_true(updated.contains("\"lang\":\"js\""))
  let code = try {
    let _ = @model.manifest_with_bridge("not json", "bridge-ir.json", "js")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
}

///|
test "W62 / CS-67 manifest_watch_files：无 manifest → []，有则读 watch_files，损坏 → 4" {
  let manifest = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"w\",\"entry\":{\"kind\":\"exec\",\"path\":\"x.js\"},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[\"dist/**\",\"*.txt\"],\"toolchain\":{\"moon\":\"0.1.20261218\"}}"
  let empty : Map[String, String] = Map([])
  assert_eq(
    @model.manifest_watch_files(@model.FileSystem::memory(empty), "u", "w"),
    [],
  )
  let files : Map[String, String] = Map([])
  files["u/manifest.json"] = manifest
  assert_eq(
    @model.manifest_watch_files(@model.FileSystem::memory(files), "u", "w"),
    ["dist/**", "*.txt"],
  )
  let bad : Map[String, String] = Map([])
  bad["u/manifest.json"] = "not json"
  let code = try {
    let _ = @model.manifest_watch_files(
      @model.FileSystem::memory(bad),
      "u",
      "w",
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
}

///|
test "W64 / CS-69 manifest_watch_files：unit 为空跳过 MF-06（replay 自动读取用）" {
  let manifest = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"other\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[\"dist/**\"],\"toolchain\":{\"moon\":\"0.1.20261218\"}}"
  let files : Map[String, String] = Map([])
  files["u/manifest.json"] = manifest
  assert_eq(
    @model.manifest_watch_files(@model.FileSystem::memory(files), "u", ""),
    ["dist/**"],
  )
  let code = try {
    let _ = @model.manifest_watch_files(
      @model.FileSystem::memory(files),
      "u",
      "w",
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
}

///|
test "W70 / CS-75 manifest bridge_json 保留原始 bridge 对象（含 lang）" {
  let text = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"u\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"bridge\":{\"ir\":\"bridge-ir.json\",\"lang\":\"js\"},\"toolchain\":{\"moon\":\"0.1.20261218\"}}"
  let manifest = @model.parse_manifest(text, "u") catch { _ => fail("parse") }
  assert_eq(manifest.bridge_ir(), Some("bridge-ir.json"))
  guard manifest.bridge_json() is Some(Json::Object(map)) else {
    fail("bridge json missing")
  }
  assert_eq(map.get("lang"), Some(Json::string("js")))
  assert_eq(map.get("ir"), Some(Json::string("bridge-ir.json")))
  let plain = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"u\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20261218\"}}"
  let parsed = @model.parse_manifest(plain, "u") catch { _ => fail("parse") }
  assert_true(parsed.bridge_json() is None)
}

///|
test "W71 / CS-76 manifest input_source_json 保留原始 input_source 对象" {
  let text = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"u\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"input_source\":{\"kind\":\"tests\",\"spec\":\"seed/tests.jsonl\"},\"toolchain\":{\"moon\":\"0.1.20261218\"}}"
  let manifest = @model.parse_manifest(text, "u") catch { _ => fail("parse") }
  guard manifest.input_source_json() is Some(Json::Object(map)) else {
    fail("input_source json missing")
  }
  assert_eq(map.get("kind"), Some(Json::string("tests")))
  assert_eq(map.get("spec"), Some(Json::string("seed/tests.jsonl")))
  let plain = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"u\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20261218\"}}"
  let parsed = @model.parse_manifest(plain, "u") catch { _ => fail("parse") }
  assert_true(parsed.input_source_json() is None)
}
