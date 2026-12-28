///|
/// W156 / CS-161：trace_lines 输出命中/耗时/stdout 长度与 sha256 前缀，绝不泄漏正文（ER-03/ER-11）。
test "W156 / CS-161 trace_lines：命中/耗时/长度与哈希前缀且不泄漏正文" {
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let rec = [
      header, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"top-secret-out\",\"stderr\":\"\"}}",
      "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"\",\"stderr\":\"hidden-err\"}}",
    ].join("\n") +
    "\n"
  let obs = rec
  let timings : Array[Int64] = [5, 7]
  let lines = @model.trace_lines(rec, obs, [], timings)
  assert_eq(lines.length(), 2)
  let out_hash = @model.sha256_hex("top-secret-out")[:12].to_owned()
  assert_eq(
    lines[0],
    "case=c0001 hit=true ms=5 stdout=14:" + out_hash + " stderr=0:e3b0c44298fc",
  )
  let err_hash = @model.sha256_hex("hidden-err")[:12].to_owned()
  assert_true(lines[1].contains("case=c0002 hit=true ms=7"))
  assert_true(lines[1].contains("stdout=0:e3b0c44298fc"))
  assert_true(lines[1].contains("stderr=10:" + err_hash))
  let joined = lines.join("\n")
  assert_false(joined.contains("top-secret-out"))
  assert_false(joined.contains("hidden-err"))
}

///|
/// W156 / CS-161：差异→hit=false；缺失/额外动作也成行；timings 不可对齐时 ms=na。
test "W156 / CS-161 trace_lines：差异/缺失/额外与耗时不可对齐" {
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let rec = [
      header, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"a\",\"stderr\":\"\"}}",
      "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"b\",\"stderr\":\"\"}}",
    ].join("\n") +
    "\n"
  let obs = [
      header, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"a\",\"stderr\":\"\"}}",
      "{\"t\":\"call\",\"id\":\"c0003\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"x\",\"stderr\":\"\"}}",
    ].join("\n") +
    "\n"
  let diffs = [
    @model.CaseDiff::new("c0001", @model.Stdout, []),
    @model.CaseDiff::new("c0002", @model.Missing, []),
    @model.CaseDiff::new("c0003", @model.Extra, []),
  ]
  let stale : Array[Int64] = [1]
  let lines = @model.trace_lines(rec, obs, diffs, stale)
  assert_eq(lines.length(), 3)
  assert_true(lines[0].has_prefix("case=c0001 hit=false ms=na "))
  assert_true(
    lines[1].has_prefix("case=c0002 hit=false ms=na stdout=na stderr=na"),
  )
  assert_true(lines[2].has_prefix("case=c0003 hit=false ms=na "))
  // 无差异且 timings 与 observed 动作数对齐 → ms 为实测值（缺失动作仍 na）
  let timings : Array[Int64] = [3, 9]
  let ok = @model.trace_lines(rec, obs, [], timings)
  assert_true(ok[0].has_prefix("case=c0001 hit=true ms=3 "))
  assert_true(ok[1].has_prefix("case=c0002 hit=false ms=na "))
  assert_true(ok[2].has_prefix("case=c0003 hit=false ms=9 "))
}
