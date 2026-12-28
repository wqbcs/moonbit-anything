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

///|
test "CS-30 --pin-clock 校验与自定义 clock 写入录制头" {
  assert_eq(
    @model.validate_pin_clock(" 2026-02-03T04:05:06Z ") catch {
      _ => ""
    },
    "2026-02-03T04:05:06Z",
  )
  assert_eq(
    @model.validate_pin_clock("2026-02-03T04:05:06.789+08:00") catch {
      _ => ""
    },
    "2026-02-03T04:05:06.789+08:00",
  )
  let bad_code = fn(raw : String) -> Int32 {
    let code = try {
      ignore(@model.validate_pin_clock(raw))
      0
    } catch {
      err => err.exit_code()
    }
    code
  }
  assert_eq(bad_code("not-a-time"), 2)
  assert_eq(bad_code("2026-13-01T00:00:00Z"), 2)
  assert_eq(bad_code("2026-01-01T24:00:00Z"), 2)
  assert_eq(bad_code("2026-01-01T00:00:00"), 2)
  let watches : Array[String] = []
  let files = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20260703",
    clock="2026-02-03T04:05:06Z",
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  assert_true(
    files.recording_text().contains("\"clock\":\"2026-02-03T04:05:06Z\""),
  )
}

///|
test "CS-50 / RF-21：record 把 expect 与 entry.path 中的环境根替换为占位符" {
  let nl_text = @model.nl()
  let observed_out = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}" +
    nl_text +
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"/proj/out.txt\\n\",\"stderr\":\"\"}}" +
    nl_text
  let watches : Array[String] = []
  let files = @model.record_from_observed(
    observed_out,
    unit="hello",
    entry_path="/proj/dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20260703",
    roots=@model.PathRoots::new("", "/proj", ""),
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  let recording = files.recording_text()
  assert_true(recording.contains("$ROOT/out.txt"))
  assert_true(!recording.contains("/proj/out.txt"))
  assert_true(recording.contains("\"path\":\"$ROOT/dist/hello.js\""))
  assert_true(files.manifest_text().contains("$ROOT/dist/hello.js"))
  let lines = @model.split_text_lines(recording)
  assert_eq(lines.length(), 2)
  let actions = @model.parse_actions(@model.tail(lines)) catch { _ => [] }
  assert_eq(actions.length(), 1)
}

///|
test "CS-52 / RF-52：record 写入 nondeterministic 到 header 与 manifest" {
  let watches : Array[String] = []
  let files = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20260703",
    nondeterministic=["time", "elapsed"],
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  let recording = files.recording_text()
  assert_true(recording.contains("\"nondeterministic\":[\"time\",\"elapsed\"]"))
  let manifest = files.manifest_text()
  assert_true(manifest.contains("\"nondeterministic\":[\"time\",\"elapsed\"]"))
  let parsed = @model.parse_manifest(manifest, "hello") catch {
    _ => @model.Manifest::new("", [], Map([]), [], "")
  }
  assert_eq(parsed.nondeterministic(), ["time", "elapsed"])
}

///|
test "RF-16 / CS-55：record 按 watch_files 裁剪 expect.files" {
  let nl_text = @model.nl()
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let action = "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\",\"files\":{\"dist/a.txt\":\"x\",\"secret/b.txt\":\"y\"}}}"
  let observed = header + nl_text + action + nl_text
  let watches : Array[String] = ["dist/**"]
  let files = @model.record_from_observed(
    observed,
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20260703",
  ) catch {
    _ => fail("record_from_observed failed")
  }
  let rec = files.recording_text()
  assert_true(rec.contains("dist/a.txt"))
  assert_true(!rec.contains("secret/b.txt"))
  let empty_watch : Array[String] = []
  let files_none = @model.record_from_observed(
    observed,
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=empty_watch,
    moon_version="0.1.20260703",
  ) catch {
    _ => fail("record_from_observed failed")
  }
  assert_true(!files_none.recording_text().contains("\"files\""))
}

///|
test "W46：record 保留 manifest 的 port / port_target 声明" {
  let watches : Array[String] = ["dist/**"]
  let files = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20260703",
    port="examples/hello/port",
    port_target="native",
  ) catch {
    _ => fail("record_from_observed failed")
  }
  let manifest = files.manifest_text()
  assert_true(manifest.contains("\"port\":\"examples/hello/port\""))
  assert_true(manifest.contains("\"port_target\":\"native\""))
  let parsed = @model.parse_manifest(manifest, "hello") catch {
    _ => fail("parse_manifest failed")
  }
  assert_eq(parsed.port(), Some("examples/hello/port"))
  assert_eq(parsed.port_target(), Some("native"))
}

///|
test "W48 / MF-14：record 以 pin clock 写入 manifest.updated_at" {
  let watches : Array[String] = []
  let files = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20260703",
    clock="2026-02-03T04:05:06Z",
  ) catch {
    _ => fail("record_from_observed failed")
  }
  let manifest = files.manifest_text()
  assert_true(manifest.contains("\"updated_at\":\"2026-02-03T04:05:06Z\""))
  let parsed = @model.parse_manifest(manifest, "hello") catch {
    _ => fail("parse_manifest failed")
  }
  assert_eq(parsed.updated_at(), Some("2026-02-03T04:05:06Z"))
  let files_default = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20260703",
  ) catch {
    _ => fail("record_from_observed failed")
  }
  let parsed_default = @model.parse_manifest(
    files_default.manifest_text(),
    "hello",
  ) catch {
    _ => fail("parse_manifest failed")
  }
  assert_eq(parsed_default.updated_at(), Some("2026-01-01T00:00:00Z"))
}

///|
test "W52 / MF-14：record 写 created_at（首次=clock，重录可保留）" {
  let watches : Array[String] = []
  let files = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20260703",
    clock="2026-02-03T04:05:06Z",
  ) catch {
    _ => fail("record_from_observed failed")
  }
  let parsed = @model.parse_manifest(files.manifest_text(), "hello") catch {
    _ => fail("parse_manifest failed")
  }
  assert_eq(parsed.created_at(), Some("2026-02-03T04:05:06Z"))
  assert_eq(parsed.updated_at(), Some("2026-02-03T04:05:06Z"))
  let files2 = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20260703",
    clock="2026-03-04T05:06:07Z",
    created_at="2026-02-03T04:05:06Z",
  ) catch {
    _ => fail("record_from_observed failed")
  }
  let parsed2 = @model.parse_manifest(files2.manifest_text(), "hello") catch {
    _ => fail("parse_manifest failed")
  }
  assert_eq(parsed2.created_at(), Some("2026-02-03T04:05:06Z"))
  assert_eq(parsed2.updated_at(), Some("2026-03-04T05:06:07Z"))
}

///|
test "W55 / RF-16：parse_watch_files 解析与 record 写 watch_files" {
  assert_eq(@model.parse_watch_files(" dist/** , *.txt,dist/** "), [
    "dist/**", "*.txt",
  ])
  for bad in ["", "   ", ",", "dist/**, ,tmp/**"] {
    let code = try {
      let _ = @model.parse_watch_files(bad)
      0
    } catch {
      err => err.exit_code()
    }
    assert_eq(code, 2)
  }
  let nl_text = @model.nl()
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let action = "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\",\"files\":{\"dist/a.txt\":\"x\",\"secret/b.txt\":\"y\"}}}"
  let observed = header + nl_text + action + nl_text
  let watches = @model.parse_watch_files("dist/**, *.txt") catch {
    _ => fail("parse_watch_files failed")
  }
  let files = @model.record_from_observed(
    observed,
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20261207",
  ) catch {
    _ => fail("record_from_observed failed")
  }
  assert_true(
    files.manifest_text().contains("\"watch_files\":[\"dist/**\",\"*.txt\"]"),
  )
  assert_true(files.recording_text().contains("dist/a.txt"))
  assert_true(!files.recording_text().contains("secret/b.txt"))
}

///|
test "W68 / W94 / W176 / CS-73 / CS-99 / CS-181 record 把 input.cwd/argv/env/stdin 中的环境根替换为占位符" {
  let nl_text = @model.nl()
  let observed_out = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"w\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}" +
    nl_text +
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[\"/proj/x\"],\"stdin\":\"/proj/in\",\"cwd\":\"/proj/work\",\"env\":{\"DATA\":\"/proj/data\",\"PLAIN\":\"v\"}},\"expect\":{\"exit\":0,\"stdout\":\"ok\",\"stderr\":\"\"}}" +
    nl_text
  let watches : Array[String] = []
  let files = @model.record_from_observed(
    observed_out,
    unit="w",
    entry_path="port.js",
    watch_files=watches,
    moon_version="0.1.20261218",
    roots=@model.PathRoots::new("", "/proj", ""),
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  let recording = files.recording_text()
  assert_true(recording.contains("\"cwd\":\"$ROOT/work\""))
  assert_true(recording.contains("\"$ROOT/x\""))
  assert_true(recording.contains("\"$ROOT/data\""))
  assert_true(recording.contains("\"PLAIN\":\"v\""))
  assert_true(recording.contains("\"$ROOT/in\""))
  assert_true(!recording.contains("/proj/in"))
  assert_true(!recording.contains("/proj/work"))
  assert_true(!recording.contains("/proj/data"))
}

///|
test "W94 / CS-99 record 支持 Windows 根在 argv/env 中的占位符变体" {
  let nl_text = @model.nl()
  let observed_out = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"w\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}" +
    nl_text +
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[\"c:/users/ada/out.txt\"],\"stdin\":\"\",\"env\":{\"CFG\":\"C:\\\\Users\\\\Ada\\\\cfg\"}},\"expect\":{\"exit\":0,\"stdout\":\"ok\",\"stderr\":\"\"}}" +
    nl_text
  let watches : Array[String] = []
  let files = @model.record_from_observed(
    observed_out,
    unit="w",
    entry_path="port.js",
    watch_files=watches,
    moon_version="0.1.20261218",
    roots=@model.PathRoots::new("", "C:\\Users\\Ada", ""),
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  let recording = files.recording_text()
  assert_true(recording.contains("\"$ROOT/out.txt\""))
  assert_true(recording.contains("\"$ROOT\\\\cfg\""))
}

///|
test "W70 / CS-75 record_from_observed 写入 bridge 字段（缺省不写）" {
  let watches : Array[String] = []
  let bridge : Json? = Some({ "ir": "bridge-ir.json", "lang": "js" })
  let files = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20261218",
    bridge?,
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  let manifest_text = files.manifest_text()
  assert_true(
    manifest_text.contains(
      "\"bridge\":{\"ir\":\"bridge-ir.json\",\"lang\":\"js\"}",
    ),
  )
  let parsed = @model.parse_manifest(manifest_text, "hello") catch {
    _ => @model.Manifest::new("", [], Map([]), [], "")
  }
  assert_true(parsed.bridge_json() is Some(_))
  let plain = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20261218",
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  assert_true(!plain.manifest_text().contains("\"bridge\""))
}

///|
test "W71 / CS-76 record_from_observed 写入 input_source 字段（缺省不写）" {
  let watches : Array[String] = []
  let input_source : Json? = Some({
    "kind": "tests",
    "spec": "seed/tests.jsonl",
  })
  let files = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20261218",
    input_source?,
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  let manifest_text = files.manifest_text()
  assert_true(
    manifest_text.contains(
      "\"input_source\":{\"kind\":\"tests\",\"spec\":\"seed/tests.jsonl\"}",
    ),
  )
  let parsed = @model.parse_manifest(manifest_text, "hello") catch {
    _ => @model.Manifest::new("", [], Map([]), [], "")
  }
  assert_true(parsed.input_source_json() is Some(_))
  let plain = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20261218",
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  assert_true(!plain.manifest_text().contains("\"input_source\""))
}

///|
test "W72 / CS-77 record_from_observed 多 target 合并与录制文件命名" {
  let watches : Array[String] = []
  let single = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20261218",
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  let m1 = @model.parse_manifest(single.manifest_text(), "hello") catch {
    _ => @model.Manifest::new("", [], Map([]), [], "")
  }
  assert_eq(m1.targets(), ["js"])
  assert_eq(m1.recording_for("js"), Some("recording.jsonl"))
  // 新 target native：保留 js，新增 recording.native.jsonl
  let native_observed = observed_text().replace(
    old="\"target\":\"js\"",
    new="\"target\":\"native\"",
  )
  let rec_map : Map[String, String] = Map([])
  rec_map["js"] = "recording.jsonl"
  let existing_targets : Array[String]? = Some(m1.targets())
  let existing_recordings : Map[String, String]? = Some(rec_map)
  let two = @model.record_from_observed(
    native_observed,
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20261218",
    existing_targets?,
    existing_recordings?,
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  let m2 = @model.parse_manifest(two.manifest_text(), "hello") catch {
    _ => @model.Manifest::new("", [], Map([]), [], "")
  }
  assert_eq(m2.targets(), ["js", "native"])
  assert_eq(m2.recording_for("js"), Some("recording.jsonl"))
  assert_eq(m2.recording_for("native"), Some("recording.native.jsonl"))
  // 已有自定义录制名：重录 js 沿用原文件名并保留 native 顺序
  let custom_map : Map[String, String] = Map([])
  custom_map["js"] = "rec-js.jsonl"
  custom_map["native"] = "rec-native.jsonl"
  let existing_targets2 : Array[String]? = Some(["js", "native"])
  let existing_recordings2 : Map[String, String]? = Some(custom_map)
  let again = @model.record_from_observed(
    observed_text(),
    unit="hello",
    entry_path="dist/hello.js",
    watch_files=watches,
    moon_version="0.1.20261218",
    existing_targets?=existing_targets2,
    existing_recordings?=existing_recordings2,
  ) catch {
    _ => @model.RecordedFiles::new("", "")
  }
  let m3 = @model.parse_manifest(again.manifest_text(), "hello") catch {
    _ => @model.Manifest::new("", [], Map([]), [], "")
  }
  assert_eq(m3.targets(), ["js", "native"])
  assert_eq(m3.recording_for("js"), Some("rec-js.jsonl"))
  assert_eq(m3.recording_for("native"), Some("rec-native.jsonl"))
}

///|
/// W132 / CS-137：record --json 报告形状（schema/unit/target/mode/actions/recording/manifest/contract）。
test "W132 / CS-137 record_report_json 形状" {
  let report = @model.record_report_json(
    unit="demo",
    target="native",
    mode="inputs",
    actions=2,
    recording="d/recording.jsonl",
    manifest="d/manifest.json",
    contract="d/contract.json",
  )
  let text = report.stringify()
  assert_true(text.contains("\"schema\":\"moonbit-anything/record@1\""))
  assert_true(text.contains("\"unit\":\"demo\""))
  assert_true(text.contains("\"target\":\"native\""))
  assert_true(text.contains("\"mode\":\"inputs\""))
  assert_true(text.contains("\"actions\":2"))
  assert_true(text.contains("\"recording\":\"d/recording.jsonl\""))
  assert_true(text.contains("\"manifest\":\"d/manifest.json\""))
  assert_true(text.contains("\"contract\":\"d/contract.json\""))
}
