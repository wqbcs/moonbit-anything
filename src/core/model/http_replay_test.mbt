///|
test "CS-33 / DR-26：HTTP 录制识别、动作解析与拒绝混合动作" {
  let recording =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"h","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
    #|{"t":"http","id":"c0001","input":{"method":"POST","url":"http://127.0.0.1:$PORT/posts","headers":{"content-type":"application/json"},"body":"{\"title\":\"a\"}"},"expect":{"status":201,"headers":{"content-type":"application/json"},"body":"{\"id\":1,\"title\":\"a\"}"}}
    #|{"t":"http","id":"c0002","input":{"method":"GET","url":"http://127.0.0.1:$PORT/posts/1","body":""},"expect":{"status":200,"headers":{},"body":{"sha256":"abc","bytes":3}}}
  assert_true(@model.recording_is_http(recording))
  let actions = @model.parse_http_actions(recording)
  assert_eq(actions.length(), 2)
  assert_eq(actions[0].id(), "c0001")
  assert_eq(actions[0].request_method(), "POST")
  assert_eq(actions[0].request_url(), "http://127.0.0.1:$PORT/posts")
  assert_eq(actions[0].request_headers(), [("content-type", "application/json")])
  assert_eq(actions[0].request_body_bytes().length(), 13)
  assert_eq(actions[1].request_body_bytes().length(), 0)
  // 非 http 录制不误判
  let call_recording =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"h","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
    #|{"t":"call","id":"c0001","input":{"argv":[]},"expect":{"exit":0,"stdout":"","stderr":""}}
  assert_true(!@model.recording_is_http(call_recording))
  // 混合动作（http + call）→ InvalidFormat（4），不静默跳过
  let mixed =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"h","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
    #|{"t":"http","id":"c0001","input":{"method":"GET","url":"http://127.0.0.1:$PORT/x"},"expect":{"status":200}}
    #|{"t":"call","id":"c0002","input":{"argv":[]},"expect":{"exit":0,"stdout":"","stderr":""}}
  let code = try {
    ignore(@model.parse_http_actions(mixed))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
  // 缺 method/url → 4
  let bad =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"h","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
    #|{"t":"http","id":"c0001","input":{"method":"GET"},"expect":{"status":200}}
  let bad_code = try {
    ignore(@model.parse_http_actions(bad))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(bad_code, 4)
}

///|
test "CS-33 / DR-28：$PORT URL 重写（仅 loopback http）" {
  assert_eq(
    @model.http_replay_url("http://127.0.0.1:$PORT/posts", 12345),
    Some("http://127.0.0.1:12345/posts"),
  )
  assert_eq(
    @model.http_replay_url("http://localhost:$PORT", 8080),
    Some("http://localhost:8080"),
  )
  assert_eq(@model.http_replay_url("http://example.com/posts", 8080), None)
  assert_eq(@model.http_replay_url("https://127.0.0.1:$PORT/x", 8080), None)
  assert_eq(@model.http_replay_url("http://127.0.0.1:9000/x", 8080), None)
}

///|
test "CS-33 / DR-29：observed body 形态镜像 + 响应头归一 + observed 行" {
  let recording =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"h","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
    #|{"t":"http","id":"c0001","input":{"method":"POST","url":"http://127.0.0.1:$PORT/posts","body":"{}"},"expect":{"status":201,"headers":{},"body":"plain"}}
    #|{"t":"http","id":"c0002","input":{"method":"GET","url":"http://127.0.0.1:$PORT/posts/1"},"expect":{"status":200,"headers":{},"body":{"sha256":"x","bytes":2}}}
  let actions = @model.parse_http_actions(recording)
  let body = @model.http_replay_body_json(
    actions[0].expected_body(),
    b"{\"id\":1}",
  )
  assert_eq(body.stringify(), "\"{\\\"id\\\":1}\"")
  let hashed = @model.http_replay_body_json(actions[1].expected_body(), b"hi")
  let sha = @model.sha256_hex_bytes(b"hi")
  assert_eq(hashed.stringify(), "{\"sha256\":\"\{sha}\",\"bytes\":2}")
  // 非 UTF-8 → b64
  let binary = @model.http_replay_body_json(
    actions[0].expected_body(),
    b"\xff\x00",
  )
  assert_true(binary.stringify().contains("\"b64\""))
  // observed_expect：状态 + 归一后的响应头（丢 connection、小写键）+ body
  let expect = actions[0].observed_expect(
    201,
    [
      ("Content-Type", "application/json"),
      ("Connection", "close"),
      ("Date", "Fri, 25 Dec 2026 12:57:44 GMT"),
    ],
    b"{\"id\":1}",
  )
  let text = expect.stringify()
  assert_true(text.contains("\"status\":201"))
  assert_true(text.contains("\"content-type\":\"application/json\""))
  assert_true(text.contains("\"date\":\"Fri, 25 Dec 2026 12:57:44 GMT\""))
  assert_true(!text.contains("connection"))
  assert_true(text.contains("\"body\":\"{\\\"id\\\":1}\""))
  // observed 行与错误 expect
  let line = @model.observed_http_line_json("c0001", expect)
  assert_true(line.contains("\"t\":\"http\""))
  assert_true(line.contains("\"id\":\"c0001\""))
  assert_true(!line.contains("\"input\""))
  // W127 / CS-132：input 注入 observed 行（计划驱动保留请求，与 DR-05 形状一致）
  let input : Json = { "method": "GET", "url": "http://127.0.0.1:$PORT/x" }
  let line_input = @model.observed_http_line_json("c9001", expect, input~)
  assert_true(line_input.contains("\"t\":\"http\""))
  assert_true(line_input.contains("\"id\":\"c9001\""))
  assert_true(
    line_input.contains(
      "\"input\":{\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"}",
    ),
  )
  assert_true(line_input.contains("\"expect\":"))
  // W76 / CS-81：files 注入 expect.files，保留原有字段
  let files : Json = { "out/a.txt": "hi" }
  let line_files = @model.observed_http_line_json("c0001", expect, files~)
  assert_true(line_files.contains("\"t\":\"http\""))
  assert_true(line_files.contains("\"id\":\"c0001\""))
  assert_true(line_files.contains("\"status\":201"))
  assert_true(line_files.contains("\"files\":{\"out/a.txt\":\"hi\"}"))
  let err = @model.http_replay_error_expect("port-exited")
  assert_eq(err.stringify(), "{\"error\":\"port-exited\"}")
  let err2 = @model.http_replay_error_expect("request-failed", detail="boom")
  assert_true(err2.stringify().contains("\"detail\":\"boom\""))
}

///|
test "DR-31 / RF-46 HTTP 计划解析：kind=http 项校验与 argv 计划区分" {
  let argv_plan = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"u\",\"items\":[{\"id\":\"c9001\",\"kind\":\"argv\",\"argv\":[\"a\"]}]}"
  assert_true(!@model.plan_is_http(argv_plan))
  let http_plan = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"u\",\"items\":[{\"id\":\"c9001\",\"kind\":\"http\",\"method\":\"POST\",\"url\":\"http://127.0.0.1:$PORT/posts\",\"headers\":{\"content-type\":\"application/json\"},\"body\":\"{\\\"title\\\":\\\"a\\\"}\"},{\"id\":\"c9002\",\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\",\"body\":{\"b64\":\"aGk=\"}}]}"
  assert_true(@model.plan_is_http(http_plan))
  let actions = @model.parse_http_plan_actions(http_plan) catch { _ => [] }
  assert_eq(actions.length(), 2)
  assert_eq(actions[0].id(), "c9001")
  assert_eq(actions[0].request_method(), "POST")
  assert_eq(actions[0].request_headers(), [("content-type", "application/json")])
  assert_eq(actions[0].request_body_bytes().length(), 13)
  assert_eq(actions[1].request_body_bytes().length(), 2)
  // argv 项混进 HTTP 计划 → InvalidFormat（4）
  let mixed = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"u\",\"items\":[{\"id\":\"c9001\",\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"},{\"id\":\"c9002\",\"kind\":\"argv\",\"argv\":[]}]}"
  let mixed_code = try {
    ignore(@model.parse_http_plan_actions(mixed))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(mixed_code, 4)
  // 坏 id / 缺 method → 4
  let bad_id = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"u\",\"items\":[{\"id\":\"x1\",\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"}]}"
  let bad_id_code = try {
    ignore(@model.parse_http_plan_actions(bad_id))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(bad_id_code, 4)
  let no_method = "{\"schema\":\"moonbit-anything/input-set@1\",\"unit\":\"u\",\"items\":[{\"id\":\"c9001\",\"kind\":\"http\",\"url\":\"http://127.0.0.1:$PORT/x\"}]}"
  let no_method_code = try {
    ignore(@model.parse_http_plan_actions(no_method))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(no_method_code, 4)
}

///|
test "CS-33 HTTP 差异归类：status→http-status、headers→http-header、body→body-field（易变头不误报）" {
  let header =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"h","target":"native","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
  let expected =
    #|{"t":"http","id":"c0001","input":{"method":"GET","url":"http://127.0.0.1:$PORT/x"},"expect":{"status":201,"headers":{"content-type":"application/json","date":"A"},"body":"{\"id\":1}"}}
  // 状态码不同（同时 date 易变头不同 → 不应产生 http-header 差异）
  let status_bad =
    #|{"t":"http","id":"c0001","expect":{"status":200,"headers":{"content-type":"application/json","date":"B"},"body":"{\"id\":1}"}}
  let d1 = @model.diff_recordings([header, expected], [header, status_bad]) catch {
    _ => []
  }
  let kinds1 : Array[String] = []
  for d in d1 {
    kinds1.push(d.kind().to_string())
  }
  assert_true(kinds1.contains("http-status"))
  assert_true(!kinds1.contains("http-header"))
  // 响应头不同（非易变头）
  let header_bad =
    #|{"t":"http","id":"c0001","expect":{"status":201,"headers":{"content-type":"text/plain","date":"B"},"body":"{\"id\":1}"}}
  let d2 = @model.diff_recordings([header, expected], [header, header_bad]) catch {
    _ => []
  }
  let kinds2 : Array[String] = []
  for d in d2 {
    kinds2.push(d.kind().to_string())
  }
  assert_true(kinds2.contains("http-header"))
  assert_true(!kinds2.contains("http-status"))
  // 响应体不同
  let body_bad =
    #|{"t":"http","id":"c0001","expect":{"status":201,"headers":{"content-type":"application/json","date":"B"},"body":"{\"id\":2}"}}
  let d3 = @model.diff_recordings([header, expected], [header, body_bad]) catch {
    _ => []
  }
  assert_eq(d3.length(), 1)
  assert_eq(d3[0].kind().to_string(), "body-field")
  assert_eq(d3[0].fields()[0].path(), "$.body")
}
