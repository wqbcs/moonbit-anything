///|
fn run_manifest() -> String {
  "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{\"kind\":\"exec\",\"path\":\"dist/hello.js\"},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20260703\"}}"
}

///|
fn run_recording(expect : String) -> String {
  "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}\n" +
  "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":" +
  expect +
  "}\n"
}

///|
fn run_fs(observed_expect : String) -> @model.FileSystem {
  let files : Map[String, String] = Map([])
  files[".mbt-anything/units/hello/manifest.json"] = run_manifest()
  files[".mbt-anything/units/hello/recording.jsonl"] = run_recording(
    "{\"exit\":0,\"stdout\":\"ok\"}",
  )
  files[".mbt-anything/units/hello/observed.jsonl"] = run_recording(
    observed_expect,
  )
  @model.FileSystem::memory(files)
}

///|
test "run_unit 从内存文件系统跑通并 pass" {
  let fs = run_fs("{\"exit\":0,\"stdout\":\"ok\"}")
  let evaluation = @model.run_unit(
    fs,
    ".mbt-anything/units/hello",
    "hello",
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Error,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.verdict().to_string(), "pass")
  assert_eq(evaluation.counts().cases(), 1)
}

///|
test "run_unit 观测不一致时 fail" {
  let fs = run_fs("{\"exit\":1,\"stdout\":\"ok\"}")
  let evaluation = @model.run_unit(
    fs,
    ".mbt-anything/units/hello",
    "hello",
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Pass,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.verdict().to_string(), "fail")
  assert_eq(evaluation.counts().diff(), 1)
}

///|
test "run_unit 缺少 observed 报 NotFound（退出码 2）" {
  let files : Map[String, String] = Map([])
  files[".mbt-anything/units/hello/manifest.json"] = run_manifest()
  files[".mbt-anything/units/hello/recording.jsonl"] = run_recording(
    "{\"exit\":0}",
  )
  let fs = @model.FileSystem::memory(files)
  let status = try {
    let _ = @model.run_unit(
      fs,
      ".mbt-anything/units/hello",
      "hello",
      true,
      true,
      moon_version="0.1.20260703",
      mbt_any_version="0.0.1",
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 2)
}

///|
test "run_unit 目录带斜杠也能定位文件" {
  let fs = run_fs("{\"exit\":0,\"stdout\":\"ok\"}")
  let evaluation = @model.run_unit(
    fs,
    ".mbt-anything/units/hello/",
    "hello",
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Error,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.verdict().to_string(), "pass")
}

///|
fn multi_target_fs() -> @model.FileSystem {
  let files : Map[String, String] = Map([])
  let manifest = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"multi\",\"entry\":{\"kind\":\"exec\",\"path\":\"dist/x.js\"},\"targets\":[\"js\",\"native\"],\"recordings\":{\"js\":\"recording.js.jsonl\",\"native\":\"recording.native.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let header = fn(target : String) -> String {
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"multi\",\"target\":\"" +
    target +
    "\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}\n"
  }
  files[".mbt-anything/units/multi/manifest.json"] = manifest
  files[".mbt-anything/units/multi/recording.js.jsonl"] = header("js") +
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"js\"}}\n"
  files[".mbt-anything/units/multi/recording.native.jsonl"] = header("native") +
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"native\"}}\n"
  files[".mbt-anything/units/multi/observed.js.jsonl"] = header("js") +
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"js\",\"stderr\":\"\"}}\n"
  files[".mbt-anything/units/multi/observed.native.jsonl"] = header("native") +
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":1,\"stdout\":\"native\",\"stderr\":\"\"}}\n"
  @model.FileSystem::memory(files)
}

///|
test "MF-11 target 选择：按 manifest.recordings 与 observed.<T>.jsonl 评估" {
  let fs = multi_target_fs()
  let js = @model.run_unit(
    fs,
    ".mbt-anything/units/multi",
    "multi",
    true,
    true,
    moon_version="0.1.20261207",
    mbt_any_version="0.0.1",
    target="js",
  )
  assert_eq(js.verdict().to_string(), "pass")
  assert_eq(js.counts().cases(), 1)
  let native = @model.run_unit(
    fs,
    ".mbt-anything/units/multi",
    "multi",
    true,
    true,
    moon_version="0.1.20261207",
    mbt_any_version="0.0.1",
    target="native",
  )
  assert_eq(native.verdict().to_string(), "fail")
  assert_eq(native.counts().diff(), 1)
}

///|
test "MF-11 未声明的 target 直接失败（清除码 4）" {
  let fs = multi_target_fs()
  let code = try {
    let _ = @model.run_unit(
      fs,
      ".mbt-anything/units/multi",
      "multi",
      true,
      true,
      moon_version="0.1.20261207",
      mbt_any_version="0.0.1",
      target="wasm-gc",
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
}

///|
test "VR-30 构建失败：kind=build 差异带 $.build 首条错误（build_detail）" {
  let fs = run_fs("{\"exit\":0,\"stdout\":\"ok\"}")
  let evaluation = @model.run_unit(
    fs,
    ".mbt-anything/units/hello",
    "hello",
    false,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    build_detail="Error: failed to run build for target Js",
  )
  assert_eq(evaluation.verdict().to_string(), "fail")
  guard evaluation.report() is { "diffs": Array(diffs), .. } else {
    fail("bad report")
  }
  let mut found = false
  for d in diffs {
    if d is { "kind": String(k), "fields": Array(fields), .. } && k == "build" {
      for f in fields {
        if f is { "path": String(p), "actual": String(a), .. } &&
          p == "$.build" &&
          a.contains("failed to run build") {
          found = true
        }
      }
    }
  }
  assert_true(found)
}

///|
test "W44 / CS-56：run_unit 的 port_source 触发 suspected-hardcode 且 fail" {
  let rec = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"alpha-value-1\",\"stderr\":\"beta-value-2\",\"note\":\"gamma-value-3\"}}\n"
  let files : Map[String, String] = Map([])
  files[".mbt-anything/units/hello/manifest.json"] = run_manifest()
  files[".mbt-anything/units/hello/recording.jsonl"] = rec
  files[".mbt-anything/units/hello/observed.jsonl"] = rec
  let fs = @model.FileSystem::memory(files)
  let ev = @model.run_unit(
    fs,
    ".mbt-anything/units/hello",
    "hello",
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    port_source="alpha-value-1 beta-value-2 gamma-value-3",
  ) catch {
    _ => fail("run_unit failed")
  }
  assert_eq(ev.verdict().to_string(), "fail")
  let report = ev.report().stringify()
  assert_true(report.contains("suspected-hardcode"))
  let ev_clean = @model.run_unit(
    fs,
    ".mbt-anything/units/hello",
    "hello",
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ => fail("run_unit failed")
  }
  assert_eq(ev_clean.verdict().to_string(), "pass")
}

///|
test "W56 / MF-15：默认录制选择（legacy 优先 / 单 target 回退 / 多 target 报错）" {
  let manifest_single = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"rec-custom.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let parsed = @model.parse_manifest(manifest_single, "hello") catch {
    _ => fail("parse_manifest failed")
  }
  let files : Map[String, String] = Map([])
  files["u/rec-custom.jsonl"] = "{\"t\":\"header\"}\n"
  files["u/observed.js.jsonl"] = "{\"t\":\"header\"}\n"
  let fs = @model.FileSystem::memory(files)
  let (rec, obs) = @model.default_recording_for(fs, "u", parsed) catch {
    _ => fail("default_recording_for failed")
  }
  assert_eq(rec, "rec-custom.jsonl")
  assert_eq(obs, "observed.js.jsonl")
  files["u/recording.jsonl"] = "{\"t\":\"header\"}\n"
  files["u/observed.jsonl"] = "{\"t\":\"header\"}\n"
  let fs_legacy = @model.FileSystem::memory(files)
  let (rec2, obs2) = @model.default_recording_for(fs_legacy, "u", parsed) catch {
    _ => fail("default_recording_for failed")
  }
  assert_eq(rec2, "recording.jsonl")
  assert_eq(obs2, "observed.jsonl")
  let manifest_multi = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{},\"targets\":[\"js\",\"native\"],\"recordings\":{\"js\":\"a.jsonl\",\"native\":\"b.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20261207\"}}"
  let parsed_multi = @model.parse_manifest(manifest_multi, "hello") catch {
    _ => fail("parse_manifest failed")
  }
  let empty : Map[String, String] = Map([])
  let fs_empty = @model.FileSystem::memory(empty)
  let code = try {
    let _ = @model.default_recording_for(fs_empty, "u", parsed_multi)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
}
