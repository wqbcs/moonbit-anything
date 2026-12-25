///|
test "RF-41 代理 URL 的 loopback 端口替换为 PORT 占位符" {
  assert_eq(
    @model.proxy_rewrite_url_port("http://127.0.0.1:41234/posts"),
    "http://127.0.0.1:$PORT/posts",
  )
  assert_eq(
    @model.proxy_rewrite_url_port("http://localhost:8080/a?x=1"),
    "http://localhost:$PORT/a?x=1",
  )
  assert_eq(
    @model.proxy_rewrite_url_port("http://[::1]:3000/p"),
    "http://[::1]:$PORT/p",
  )
  assert_eq(
    @model.proxy_rewrite_url_port("http://127.0.0.1/posts"),
    "http://127.0.0.1/posts",
  )
  assert_eq(
    @model.proxy_rewrite_url_port("http://example.com:8080/posts"),
    "http://example.com:8080/posts",
  )
}

///|
test "RF-40 代理目标 URL 解析（absolute-form / origin-form / https 拒绝）" {
  assert_eq(
    @model.proxy_target_url("http://127.0.0.1:1/posts", None),
    Some("http://127.0.0.1:1/posts"),
  )
  assert_eq(
    @model.proxy_target_url("/posts", Some("127.0.0.1:9")),
    Some("http://127.0.0.1:9/posts"),
  )
  assert_eq(@model.proxy_target_url("/posts", None), None)
  assert_eq(@model.proxy_target_url("https://a/b", Some("h")), None)
}

///|
test "RF-42 捕获头部归一（小写排序、丢弃 hop-by-hop；易变头保留供比对归一）" {
  let req : Array[(String, String)] = [
    ("Host", "127.0.0.1:9000"),
    ("Content-Type", "application/json"),
    ("Content-Length", "15"),
    ("Connection", "keep-alive"),
    ("X-Trace", "1"),
    ("Accept", "*/*"),
  ]
  let req_norm = @model.proxy_normalize_request_headers(req)
  assert_eq(req_norm, [
    ("accept", "*/*"),
    ("content-type", "application/json"),
    ("x-trace", "1"),
  ])
  let resp : Array[(String, String)] = [
    ("Content-Type", "application/json"),
    ("Date", "Tue, 22 Dec 2026 19:04:46 GMT"),
    ("ETag", "\"1\""),
    ("Set-Cookie", "a=b"),
    ("Server", "x"),
    ("Content-Length", "10"),
    ("Transfer-Encoding", "chunked"),
    ("Connection", "keep-alive"),
  ]
  let resp_norm = @model.proxy_normalize_response_headers(resp)
  // 响应头只丢 hop-by-hop（transfer-encoding/connection）；易变头保留，留给比对期 RF-19
  assert_eq(resp_norm, [
    ("content-length", "10"),
    ("content-type", "application/json"),
    ("date", "Tue, 22 Dec 2026 19:04:46 GMT"),
    ("etag", "\"1\""),
    ("server", "x"),
    ("set-cookie", "a=b"),
  ])
}

///|
test "RF-18 body 表示：未开 save-cases 存 sha256+bytes；开了存明文/b64" {
  let hashed = @model.proxy_body_json(b"abc")
  let hashed_text = hashed.stringify()
  assert_true(hashed_text.contains("\"sha256\":"))
  assert_true(
    hashed_text.contains(
      "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
    ),
  )
  assert_true(hashed_text.contains("\"bytes\":3"))
  let plain = @model.proxy_body_json(b"{\"a\":1}", save_cases=true)
  assert_eq(plain.stringify(), "\"{\\\"a\\\":1}\"")
}

///|
test "RF-43/RF-17 http 动作渲染：PORT 占位符、头部归一、body 明文/哈希" {
  let capture = @model.ProxyCapture::new(
    "POST",
    "http://127.0.0.1:41234/posts",
    [("Content-Type", "application/json"), ("Host", "127.0.0.1:41234")],
    b"{\"title\":\"a\"}",
    201,
    [
      ("content-type", "application/json"),
      ("date", "Tue, 22 Dec 2026 19:04:46 GMT"),
      ("etag", "\"1\""),
      ("transfer-encoding", "chunked"),
    ],
    b"{\"id\":1,\"title\":\"a\"}",
  )
  let lines = @model.proxy_capture_actions([capture], save_cases=true)
  assert_eq(lines.length(), 1)
  let line = lines[0]
  assert_true(line.contains("\"t\":\"http\""))
  assert_true(line.contains("\"id\":\"c0001\""))
  assert_true(line.contains("http://127.0.0.1:$PORT/posts"))
  assert_true(line.contains("\"content-type\":\"application/json\""))
  assert_true(line.contains("\"date\""))
  assert_true(line.contains("\"etag\""))
  assert_true(!line.contains("\"transfer-encoding\""))
  assert_true(line.contains("\"body\":\"{\\\"id\\\":1"))
  let hashed = @model.proxy_capture_actions([capture], save_cases=false)
  assert_true(hashed[0].contains("\"sha256\""))
  assert_true(!hashed[0].contains("title"))
}

///|
test "proxy_observed_text 生成 header + 多条动作（id 递增）" {
  let mk = fn() {
    @model.ProxyCapture::new(
      "GET",
      "http://127.0.0.1:1/posts/1",
      [],
      b"",
      200,
      [("content-type", "application/json")],
      b"ok",
    )
  }
  let text = @model.proxy_observed_text(
    [mk(), mk()],
    unit="u",
    target="js",
    save_cases=true,
  )
  let lines = text.split("\n").collect().map(s => s.to_owned())
  assert_eq(lines.length(), 4)
  assert_true(lines[0].contains("\"t\":\"header\""))
  assert_true(lines[0].contains("\"unit\":\"u\""))
  assert_true(lines[1].contains("\"id\":\"c0001\""))
  assert_true(lines[2].contains("\"id\":\"c0002\""))
  // pin-clock 透传到 observed header（与录制 pins.clock 一致，RF-36）
  let timed = @model.proxy_observed_text(
    [mk()],
    unit="u",
    target="js",
    save_cases=true,
    clock="2026-02-03T04:05:06Z",
  )
  let timed_lines = timed.split("\n").collect().map(s => s.to_owned())
  assert_true(timed_lines[0].contains("\"clock\":\"2026-02-03T04:05:06Z\""))
}

///|
test "RF-20/44 --save-cases 与 --synthetic 成对校验、--target 取值" {
  @model.validate_save_cases(false, false)
  @model.validate_save_cases(true, true)
  let usage_code = fn(f : () -> Unit raise @model.EngineError) -> Int32 {
    let status = try {
      f()
      0
    } catch {
      err => err.exit_code()
    }
    status
  }
  assert_eq(usage_code(() => @model.validate_save_cases(true, false)), 2)
  assert_eq(usage_code(() => @model.validate_save_cases(false, true)), 2)
  assert_eq(@model.resolve_proxy_target(None), "js")
  assert_eq(@model.resolve_proxy_target(Some("native")), "native")
  let target_status = fn(raw : String?) -> Int32 {
    let status = try {
      ignore(@model.resolve_proxy_target(raw))
      0
    } catch {
      err => err.exit_code()
    }
    status
  }
  assert_eq(target_status(Some("wasm-gc")), 2)
  assert_eq(target_status(Some("bogus")), 2)
}
