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
