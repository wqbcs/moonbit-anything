///|
/// W231 / CS-217：大录制（>10k 用例）性能与内存行为基线——10000 条动作解析+比对+裁决。
/// 仅防量级回归（阈值 30s）；实际运行由 CI/本地计时观察（见 architecture.md §6 对账）。
fn perf_large_recording(count : Int32) -> Array[String] {
  let lines : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"perf-large\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
  ]
  let mut i = 1
  while i <= count {
    let digits = i.to_string()
    let id = "c" + "0".repeat(5 - digits.length()) + digits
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
test "W231 / CS-217 大录制性能基线：10000 条动作解析+比对+裁决 < 30s（回归警报）" {
  let lines = perf_large_recording(10000)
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
  assert_eq(evaluation.counts().cases(), 10000)
  let elapsed = @async.now() - start
  assert_true(elapsed < 30000)
}
