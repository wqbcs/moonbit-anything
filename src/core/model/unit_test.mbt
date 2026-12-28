///|
fn unit_manifest() -> String {
  "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{\"kind\":\"exec\",\"path\":\"dist/hello.js\"},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20260703\"}}"
}

///|
fn unit_lines() -> Array[String] {
  [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\"}}",
  ]
}

///|
test "unit 级入口：manifest + 已知差异 + 录制 一次跑通" {
  let known = "{\"case_id\":\"c0001\",\"skip\":true,\"reason\":\"driver-skip\"}\n"
  let lines = unit_lines()
  let evaluation = @model.evaluate_unit(
    unit_manifest(),
    "hello",
    lines,
    lines,
    known,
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
  assert_eq(evaluation.counts().cases(), 1)
  assert_eq(evaluation.counts().skipped(), 1)
  assert_eq(evaluation.counts().matched(), 0)
  assert_true(evaluation.counts().is_consistent())
}

///|
test "unit 级入口：manifest 缺该 target 录制必须报错（MF-11）" {
  let lines = unit_lines()
  let status = try {
    let _ = @model.evaluate_unit(
      unit_manifest(),
      "hello",
      lines,
      lines,
      "",
      true,
      true,
      moon_version="0.1.20260703",
      mbt_any_version="0.0.1",
    )
    0
  } catch {
    err => err.exit_code()
  }
  // manifest 有 js 录制，header 也是 js → 正常；用 native header 触发 MF-11
  let native_lines : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"native\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
  ]
  let native_status = try {
    let _ = @model.evaluate_unit(
      unit_manifest(),
      "hello",
      native_lines,
      native_lines,
      "",
      true,
      true,
      moon_version="0.1.20260703",
      mbt_any_version="0.0.1",
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 0)
  assert_eq(native_status, 4)
}

///|
test "VR-10 unit 入口：有豁免但未显式接受必须报错" {
  let known = "{\"case_id\":\"c0001\",\"kind\":\"stdout\",\"reason\":\"版本号\",\"reviewer\":\"alice\"}"
  let lines = unit_lines()
  let status = try {
    let _ = @model.evaluate_unit(
      unit_manifest(),
      "hello",
      lines,
      lines,
      known,
      true,
      true,
      moon_version="0.1.20260703",
      mbt_any_version="0.0.1",
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "VR-10 unit 入口：显式接受后豁免生效" {
  let known = "{\"case_id\":\"c0001\",\"kind\":\"stdout\",\"reason\":\"版本号\",\"reviewer\":\"alice\"}"
  let expected : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"a\"}}",
  ]
  let observed : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"b\"}}",
  ]
  let evaluation = @model.evaluate_unit(
    unit_manifest(),
    "hello",
    expected,
    observed,
    known,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    accepted_count=1,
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
test "W154 / CS-159：evaluate_unit 阶段钩子按 compare→judge 顺序发出 begin/end" {
  let lines = unit_lines()
  let events : Array[String] = []
  let hook = fn(stage : String, phase : String) -> Unit {
    events.push(stage + ":" + phase)
  }
  let _ = @model.evaluate_unit(
    unit_manifest(),
    "hello",
    lines,
    lines,
    "",
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    stage_hook=hook,
  ) catch {
    _ => fail("unexpected engine error")
  }
  assert_eq(events, ["compare:begin", "compare:end", "judge:begin", "judge:end"])
}
