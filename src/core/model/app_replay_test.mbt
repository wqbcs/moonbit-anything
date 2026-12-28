///|
test "W210 / CS-198 + W217 app 子命令解析（replay/record 实现 / 未知与缺子命令）" {
  assert_eq(@model.resolve_app_subcommand(["app", "replay", "hello"]), 2)
  assert_eq(@model.resolve_app_subcommand(["app", "record", "hello"]), 2)
  let cases : Array[(Array[String], String)] = [
    (["app"], "app 需要子命令"),
    (["app", "bogus"], "未知子命令: app bogus"),
  ]
  for pair in cases {
    let (code, message) = try {
      let _ = @model.resolve_app_subcommand(pair.0)
      (0, "")
    } catch {
      err => (err.exit_code(), err.message())
    }
    assert_eq(code, 2)
    assert_true(message.contains(pair.1))
  }
}

///|
test "W210 / CS-198 app replay 输出路径缺省与防覆盖" {
  assert_eq(
    @model.app_replay_output_path(".mbt-anything/units/shop", None),
    ".mbt-anything/units/shop/observed.jsonl",
  )
  assert_eq(
    @model.app_replay_output_path(
      ".mbt-anything/units/shop",
      Some("out/obs.jsonl"),
    ),
    "out/obs.jsonl",
  )
  for blocked in ["session.json", "recording.jsonl"] {
    let code = try {
      let _ = @model.app_replay_output_path(
        ".mbt-anything/units/shop",
        Some(".mbt-anything/units/shop/" + blocked),
      )
      0
    } catch {
      err => err.exit_code()
    }
    assert_eq(code, 2)
  }
}

///|
test "W210 / CS-198 app-replay@1 报告 JSON 与人读行" {
  let entries : Array[(String, String, String, Int32)] = [
    ("web", "exec", "dist/index.js", 3),
    ("api", "node", "server.mjs", 2),
  ]
  let counts = @model.Counts::new(5, 4, 1, 0, 0)
  let report = @model.app_replay_report_json(
    unit="shop",
    target="js",
    verdict=@model.Verdict::Fail,
    counts~,
    entries~,
    observed=".x/observed.jsonl",
    not_proven=["new-input: not run"],
  )
  let text = report.stringify()
  assert_true(text.contains("\"schema\":\"moonbit-anything/app-replay@1\""))
  assert_true(text.contains("\"unit\":\"shop\""))
  assert_true(text.contains("\"target\":\"js\""))
  assert_true(text.contains("\"verdict\":\"fail\""))
  assert_true(text.contains("\"cases\":5"))
  assert_true(text.contains("\"matched\":4"))
  assert_true(text.contains("\"name\":\"web\""))
  assert_true(text.contains("\"kind\":\"node\""))
  assert_true(text.contains("\"observed\":\".x/observed.jsonl\""))
  assert_true(text.contains("new-input: not run"))
  assert_eq(
    @model.app_replay_summary_line(
      unit="shop",
      target="js",
      verdict=@model.Verdict::Pass,
      entries=2,
      cases=5,
    ),
    "app replay: unit=shop target=js verdict=pass entries=2 cases=5",
  )
  assert_eq(
    @model.app_replay_entry_line(name="web", kind="exec", cases=3),
    "  entry web (exec) cases=3",
  )
}

///|
test "W217 / CS-206 app-record@1 报告与人读摘要" {
  let report = @model.app_record_report_json(
    unit="shop",
    target="js",
    actions=2,
    recording=".mbt-anything/units/shop/recording.jsonl",
    manifest=".mbt-anything/units/shop/manifest.json",
    contract=".mbt-anything/units/shop/contract.json",
  )
  let text = report.stringify()
  assert_true(text.contains("\"schema\":\"moonbit-anything/app-record@1\""))
  assert_true(text.contains("\"unit\":\"shop\""))
  assert_true(text.contains("\"target\":\"js\""))
  assert_true(text.contains("\"actions\":2"))
  assert_true(
    text.contains("\"recording\":\".mbt-anything/units/shop/recording.jsonl\""),
  )
  assert_eq(
    @model.app_record_summary_line(
      unit="shop",
      target="js",
      actions=2,
      recording="r.jsonl",
    ),
    "app record: unit=shop target=js actions=2 -> r.jsonl",
  )
}
