///|
test "DR-04/DR-05/DR-09 解析 one-shot 回放录制（header 原样保留）" {
  let text = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\"}\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[\"--x\"],\"stdin\":\"in\",\"cwd\":\"sub\",\"env\":{\"A\":\"1\"}},\"expect\":{\"exit\":0}}\n"
  assert_eq(
    @model.replay_header_line(text),
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\"}",
  )
  let calls = @model.parse_replay_calls(text)
  assert_eq(calls.length(), 1)
  assert_eq(calls[0].id(), "c0001")
  assert_eq(calls[0].argv(), ["--x"])
  assert_eq(calls[0].stdin_text(), "in")
  assert_eq(calls[0].cwd(), "sub")
  assert_eq(calls[0].env().get("A"), Some("1"))
}

///|
test "DR-08 非 call 动作明确报错；observed 行保留 input 并写 expect" {
  let stateful = "{\"t\":\"header\"}\n{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{}}\n"
  let status = try {
    let _ = @model.parse_replay_calls(stateful)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
  let text = "{\"t\":\"header\"}\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}\n"
  let call = @model.parse_replay_calls(text)[0]
  let line = @model.observed_call_line(call, 1, "out", "err")
  let parsed = @json.parse(line.clamped_view())
  guard parsed
    is {
      "t": String(kind),
      "id": String(id),
      "input": Object(_),
      "expect": {
        "exit": Number(exit, ..),
        "stdout": String(out),
        "stderr": String(err),
        ..
      },
      ..
    } else {
    fail("bad observed line")
  }
  assert_eq(kind, "call")
  assert_eq(id, "c0001")
  assert_eq(exit.to_int(), 1)
  assert_eq(out, "out")
  assert_eq(err, "err")
  // 超时/启动失败形态
  let timeout_line = @model.observed_call_line(
    call,
    -1,
    "",
    "",
    error_code="timeout",
  )
  assert_true(timeout_line.contains("\"error\":\"timeout\""))
  assert_true(timeout_line.contains("\"exit\":-1"))
}

///|
test "IP-06 FileSystem.with_override：只覆盖目标文件，其余委派原 FS" {
  let files : Map[String, String] = Map([])
  files["a.txt"] = "A"
  files["observed.jsonl"] = "old"
  let base = @model.FileSystem::memory(files)
  let overlayed = base.with_override("observed.jsonl", "new")
  assert_eq(overlayed.read("a.txt"), "A")
  assert_eq(overlayed.read("observed.jsonl"), "new")
  assert_true(overlayed.exists("observed.jsonl"))
  assert_false(overlayed.exists("missing.txt"))
}
