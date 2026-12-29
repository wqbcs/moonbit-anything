///|
test "W221 / CS-209 resolve_go_mode 二选一与缺失错误" {
  assert_eq(
    @model.resolve_go_mode(Some("o.jsonl"), None),
    ("observed", "o.jsonl"),
  )
  assert_eq(
    @model.resolve_go_mode(None, Some("in.json")),
    ("inputs", "in.json"),
  )
  for pair in [(None, None), (Some("o"), Some("i"))] {
    let (code, message) = try {
      let _ = @model.resolve_go_mode(pair.0, pair.1)
      (0, "")
    } catch {
      err => (err.exit_code(), err.message())
    }
    assert_eq(code, 2)
    assert_true(message.contains("go"))
  }
}

///|
test "W221 / CS-209 go 子命令参数数组" {
  let rec = @model.go_record_args(
    unit="u",
    dir="d",
    entry="e.js",
    mode="observed",
    mode_path="o.jsonl",
    root="r",
    watch_files="a/**",
    nondeterministic="time",
    pin_clock="2026-01-01T00:00:00Z",
  )
  assert_eq(rec, [
    "record", "u", "--dir", "d", "--entry", "e.js", "--observed", "o.jsonl", "--root",
    "r", "--watch-files", "a/**", "--nondeterministic", "time", "--pin-clock", "2026-01-01T00:00:00Z",
  ])
  let rec_inputs = @model.go_record_args(
    unit="u",
    dir="d",
    entry="e.js",
    mode="inputs",
    mode_path="in.json",
  )
  assert_eq(rec_inputs, [
    "record", "u", "--dir", "d", "--entry", "e.js", "--inputs", "in.json",
  ])
  assert_eq(@model.go_bridge_args(unit="u", dir="d", out="p"), [
    "bridge", "u", "--dir", "d", "--out", "p", "--force",
  ])
  let gate = @model.go_gate_args(
    unit="u",
    dir="d",
    target="js",
    port="port",
    strict=true,
    float_tolerance="1e-9",
    accept_known_diffs="1",
  )
  assert_eq(gate, [
    "gate", "u", "--dir", "d", "--target", "js", "--port", "port", "--strict", "--float-tolerance",
    "1e-9", "--accept-known-diffs", "1",
  ])
}

///|
test "W221 / CS-209 go_gate_report 校验与 go@1 报告" {
  let ok = "{\"schema\":\"moonbit-anything/report@1\",\"unit\":\"u\",\"target\":\"js\",\"verdict\":\"pass\"}"
  let report = @model.go_gate_report(ok)
  assert_eq(@model.go_report_field_string(report, "verdict"), Some("pass"))
  for
    bad in [
      "not json", "{\"schema\":\"moonbit-anything/report@1\",\"verdict\":\"maybe\"}",
      "{\"schema\":\"moonbit-anything/other@1\",\"verdict\":\"pass\"}",
    ] {
    let code = try {
      let _ = @model.go_gate_report(bad)
      0
    } catch {
      err => err.exit_code()
    }
    assert_eq(code, 4)
  }
  let steps : Array[(String, Int32, String)] = [
    ("record", 0, ""),
    ("gate", 1, ""),
  ]
  let go = @model.go_report_json(
    unit="u",
    target="js",
    verdict="fail",
    steps~,
    gate=report,
  )
  let text = go.stringify()
  assert_true(text.contains("\"schema\":\"moonbit-anything/go@1\""))
  assert_true(text.contains("\"verdict\":\"fail\""))
  assert_true(text.contains("\"name\":\"record\""))
  assert_true(text.contains("\"gate\":{"))
  let once : Array[(String, Int32, String)] = [("record", 0, "")]
  let stopped = @model.go_report_json(unit="u", target="", steps=once)
  let stopped_text = stopped.stringify()
  assert_true(stopped_text.contains("\"verdict\":null"))
  assert_true(stopped_text.contains("\"gate\":null"))
}
