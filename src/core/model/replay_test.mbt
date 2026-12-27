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

///|
test "DR-07 truncate_capture：超 1 MiB 截断并记录原始字节数，observed 带 truncated" {
  let small = "hello"
  let (same, total) = @model.truncate_capture(small, 1024)
  assert_eq(same, small)
  assert_eq(total, 0)
  let big = "é".repeat(4)
  // "é" UTF-8 为 2 字节：总共 8 字节，截断到 5 字节时会落在字符边界前
  let (head, bytes) = @model.truncate_capture(big, 5)
  assert_eq(bytes, 8)
  // 5 字节 = 2 个完整 é（4 字节）+ 1 个不完整字节，decode_lossy 补一个 U+FFFD
  let replacement = match (0xFFFD).to_char() {
    Some(ch) => ch
    None => fail("no replacement char")
  }
  assert_eq(head, "éé" + String::from_array([replacement]))
  let text = "{\"t\":\"header\"}\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}\n"
  let call = @model.parse_replay_calls(text)[0]
  let line = @model.observed_call_line(
    call,
    0,
    "out",
    "err",
    truncated_stream="stderr",
    truncated_bytes=2097152,
  )
  guard @json.parse(line.clamped_view())
    is {
      "expect": {
        "truncated": {
          "stream": String(stream),
          "bytes": Number(total_bytes, ..),
          ..
        },
        ..
      },
      ..
    } else {
    fail("missing truncated field")
  }
  assert_eq(stream, "stderr")
  assert_eq(total_bytes.to_int(), 2097152)
}

///|
test "DR-20…DR-23 stateful 解析、请求行与响应 expect" {
  let text = "{\"t\":\"header\"}\n{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"TextStats\",\"args\":[\"\\t\"]},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}\n{\"t\":\"method\",\"id\":\"c0002\",\"input\":{\"handle\":\"h1\",\"method\":\"add\",\"args\":[\"a.b.c\"]},\"expect\":{\"ok\":1}}\n"
  assert_true(@model.recording_is_stateful(text))
  let actions = @model.parse_stateful_actions(text)
  assert_eq(actions.length(), 2)
  let ctor_req = @json.parse(
    @model.stateful_request_line(actions[0]).clamped_view(),
  )
  guard ctor_req
    is { "op": String(op), "class": String(cls), "args": Array(args), .. } else {
    fail("bad ctor request")
  }
  assert_eq(op, "ctor")
  assert_eq(cls, "TextStats")
  assert_eq(args.length(), 1)
  let method_req = @json.parse(
    @model.stateful_request_line(actions[1]).clamped_view(),
  )
  guard method_req
    is {
      "op": String(mop),
      "handle": String(handle),
      "method": String(mname),
      "args": Array(margs),
      ..
    } else {
    fail("bad method request")
  }
  assert_eq(mop, "method")
  assert_eq(handle, "h1")
  assert_eq(mname, "add")
  assert_eq(margs.length(), 1)
  let expect = @model.parse_response_json("{\"ok\":1}")
  assert_true(expect is Some(_))
  assert_true(@model.parse_response_json("not-json") is None)
  let line = @model.observed_stateful_line(
    actions[0],
    @model.stateful_error_expect("timeout"),
  )
  let parsed = @json.parse(line.clamped_view())
  guard parsed
    is {
      "t": String(t),
      "id": String(id),
      "input": Object(_),
      "expect": { "error": String(err), .. },
      ..
    } else {
    fail("bad stateful observed")
  }
  assert_eq(t, "ctor")
  assert_eq(id, "c0001")
  assert_eq(err, "timeout")
  // W77 / CS-82：files 合入 expect.files 并保留响应字段
  let with_files = @model.observed_stateful_line(
    actions[0],
    Json::object({ "handle": Json::string("h1") }),
    files=Json::object({ "out/x.txt": Json::string("hi") }),
  )
  assert_true(with_files.contains("\"files\":{\"out/x.txt\":\"hi\"}"))
  assert_true(with_files.contains("\"handle\":\"h1\""))
  assert_true(
    @model.stateful_err_expect("port-exited")
    .stringify()
    .contains("\"err\":\"port-exited\""),
  )
}

///|
test "DR-16/DR-18 parse_plan_items 与 observed_plan_line" {
  let plan = "{\"schema\":\"moonbit-anything/input-set@1\",\"items\":[{\"id\":\"c9000\",\"argv\":[\"--x\"],\"stdin\":\"in\",\"env\":{\"A\":\"1\"}},{\"id\":\"c9001\",\"argv\":[]}]}"
  let items = @model.parse_plan_items(plan)
  assert_eq(items.length(), 2)
  assert_eq(items[0].id(), "c9000")
  assert_eq(items[0].argv(), ["--x"])
  assert_eq(items[0].stdin_text(), "in")
  assert_eq(items[0].cwd(), ".")
  assert_eq(items[0].env().get("A"), Some("1"))
  let line = @model.observed_plan_line(items[0], 0, "ok", "")
  guard @json.parse(line.clamped_view())
    is {
      "t": String(t),
      "id": String(id),
      "input": { "argv": Array(argv), "stdin": String(stdin), .. },
      "expect": { "exit": Number(exit, ..), "stdout": String(out), .. },
      ..
    } else {
    fail("bad plan observed line")
  }
  assert_eq(t, "call")
  assert_eq(id, "c9000")
  assert_eq(argv.length(), 1)
  assert_eq(stdin, "in")
  assert_eq(exit.to_int(), 0)
  assert_eq(out, "ok")
  // DR-18：非法 id 明确报错
  let bad = "{\"items\":[{\"id\":\"i0001\"}]}"
  let status = try {
    let _ = @model.parse_plan_items(bad)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "RF-14 observed 行支持二进制流 b64（stdout/stderr 为 Json）" {
  let text = "{\"t\":\"header\"}\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}\n"
  let call = @model.parse_replay_calls(text)[0]
  let stdout_json : Json = { "b64": "//4A" }
  let line = @model.observed_call_line_json(
    call,
    0,
    stdout_json,
    Json::string("err"),
  )
  let parsed = @json.parse(line.clamped_view())
  guard parsed
    is {
      "expect": {
        "stdout": { "b64": String(raw), .. },
        "stderr": String(err),
        ..
      },
      ..
    } else {
    fail("bad observed line")
  }
  assert_eq(raw, "//4A")
  assert_eq(err, "err")
  let text_line = @model.observed_call_line(call, 0, "out", "err")
  assert_true(text_line.contains("\"stdout\":\"out\""))
}

///|
test "CS-55 is_js_entry：大小写不敏感后缀判定" {
  assert_true(@model.is_js_entry("port.js"))
  assert_true(@model.is_js_entry("PORT.JS"))
  assert_true(@model.is_js_entry("a.Mjs"))
  assert_true(@model.is_js_entry("x.cjs"))
  assert_false(@model.is_js_entry("port.mbt"))
  assert_false(@model.is_js_entry("portjs"))
}

///|
test "W61 / CS-66 observed 行可带 expect.files（无 files 时不出现该键）" {
  let text = "{\"t\":\"header\"}\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}\n"
  let call = @model.parse_replay_calls(text)[0]
  let files : Json? = Some({ "dist/a.txt": "x" })
  let line = @model.observed_call_line_json(
    call,
    0,
    Json::string(""),
    Json::string(""),
    files?,
  )
  let parsed = @json.parse(line.clamped_view())
  guard parsed
    is { "expect": { "files": { "dist/a.txt": String(content), .. }, .. }, .. } else {
    fail("bad observed line")
  }
  assert_eq(content, "x")
  let plain = @model.observed_call_line(call, 0, "out", "err")
  assert_true(!plain.contains("\"files\""))
  let text_line = @model.observed_call_line(call, 0, "out", "err", files?)
  assert_true(text_line.contains("\"files\":{\"dist/a.txt\":\"x\"}"))
  // plan observed 行同样支持 files
  let plan = "{\"schema\":\"moonbit-anything/input-set@1\",\"items\":[{\"id\":\"c9001\",\"argv\":[]}]}"
  let item = @model.parse_plan_items(plan)[0]
  let plan_plain = @model.observed_plan_line(item, 0, "ok", "")
  assert_true(!plan_plain.contains("\"files\""))
  let plan_line = @model.observed_plan_line(item, 0, "ok", "", files?)
  assert_true(plan_line.contains("\"files\":{\"dist/a.txt\":\"x\"}"))
}

///|
test "W65 / CS-70 observed_plan_line 保留非默认 cwd 与非空 env（可被回放读取）" {
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let plan = "{\"schema\":\"moonbit-anything/input-set@1\",\"items\":[{\"id\":\"c9001\",\"argv\":[\"a\"],\"cwd\":\"work/sub\",\"env\":{\"B\":\"2\",\"A\":\"1\"}},{\"id\":\"c9002\",\"argv\":[]}]}"
  let items = @model.parse_plan_items(plan)
  let line = @model.observed_plan_line(items[0], 0, "ok", "")
  let parsed = @json.parse(line.clamped_view())
  guard parsed
    is { "input": { "cwd": String(cwd), "env": Object(env), .. }, .. } else {
    fail("bad plan observed line")
  }
  assert_eq(cwd, "work/sub")
  assert_eq(env.length(), 2)
  assert_true(line.contains("\"env\":{\"A\":\"1\",\"B\":\"2\"}"))
  // 回放解析能把 cwd/env 还原到 ReplayCall
  let calls = @model.parse_replay_calls(header + "\n" + line + "\n")
  assert_eq(calls[0].cwd(), "work/sub")
  assert_eq(calls[0].env().get("A"), Some("1"))
  assert_eq(calls[0].env().get("B"), Some("2"))
  // 默认 cwd "." 与空 env 不写入键
  let default_line = @model.observed_plan_line(items[1], 0, "ok", "")
  assert_true(!default_line.contains("\"cwd\""))
  assert_true(!default_line.contains("\"env\""))
}

///|
/// W130 / CS-135：replay --json 报告形状（schema/wrote/out）。
test "W130 / CS-135 replay_report_json 形状：schema/wrote/out" {
  let report = @model.replay_report_json(wrote=2, out="observed.jsonl")
  let text = report.stringify()
  assert_true(text.contains("\"schema\":\"moonbit-anything/replay@1\""))
  assert_true(text.contains("\"wrote\":2"))
  assert_true(text.contains("\"out\":\"observed.jsonl\""))
}
