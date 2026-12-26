///|
/// IP-18 性能基线回归警报：1000 条动作也不得慢于 5s（实测约 0.x s；仅防量级回归，避免 CI 抖动误报）。
fn perf_recording(count : Int32) -> Array[String] {
  let lines : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"perf\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
  ]
  let mut i = 1
  while i <= count {
    let digits = i.to_string()
    let id = "c" + "0".repeat(4 - digits.length()) + digits
    lines.push(
      "{\"t\":\"call\",\"id\":\"" +
      id +
      "\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\",\"stderr\":\"\"}}",
    )
    i = i + 1
  }
  lines
}

///|
test "性能基线：1000 条动作解析+比对+裁决 < 5s（回归警报）" {
  let lines = perf_recording(1000)
  let start = @async.now()
  let diffs = @model.diff_recordings(lines, lines) catch {
    _ => fail("diff_recordings failed")
  }
  assert_eq(diffs.length(), 0)
  let evaluation = @model.evaluate(
    lines,
    lines,
    [],
    0,
    true,
    true,
    moon_version="0.1.20261207",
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
  assert_eq(evaluation.counts().cases(), 1000)
  let elapsed = @async.now() - start
  assert_true(elapsed < 5000)
}
