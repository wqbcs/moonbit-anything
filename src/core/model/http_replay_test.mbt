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
  let err = @model.http_replay_error_expect("port-exited")
  assert_eq(err.stringify(), "{\"error\":\"port-exited\"}")
  let err2 = @model.http_replay_error_expect("request-failed", detail="boom")
  assert_true(err2.stringify().contains("\"detail\":\"boom\""))
}
