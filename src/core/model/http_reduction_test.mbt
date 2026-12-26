///|
test "RD-08/RD-09 HTTP 归约纯助手：请求变换、单-item 计划回读、from id 与录制原请求" {
  let header =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"h","target":"native","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
  let req = @model.HttpReduceRequest::new(
    "POST",
    "http://127.0.0.1:$PORT/posts/__fuzz__?x=1",
    [("content-type", "application/json")],
    "{\"title\":\"a\"}",
  )
  let stripped = @model.http_reduce_strip_fuzz_url(req)
  assert_eq(stripped.url(), "http://127.0.0.1:$PORT/posts?x=1")
  assert_eq(@model.http_reduce_with_body(req, "").body(), "")
  assert_eq(@model.http_reduce_with_headers(req, []).headers().length(), 0)
  assert_eq(@model.http_reduce_with_method(req, "GET").request_method(), "GET")
  let plan = @model.http_reduce_plan_text(header, req) catch { _ => "" }
  let actions = @model.parse_http_plan_actions(plan) catch { _ => [] }
  assert_eq(actions.length(), 1)
  assert_eq(actions[0].id(), "c9999")
  assert_eq(actions[0].request_method(), "POST")
  assert_eq(actions[0].request_url(), req.url())
  assert_eq(actions[0].request_headers(), [("content-type", "application/json")])
  // from id 保留（http 计划项）
  let from_plan =
    #|{"schema":"moonbit-anything/input-set@1","unit":"h","target":"native","items":[{"id":"c9010","from":"c0001","kind":"http","method":"GET","url":"http://127.0.0.1:$PORT/x"}]}
  let from_actions = @model.parse_http_plan_actions(from_plan) catch { _ => [] }
  assert_eq(from_actions.length(), 1)
  assert_eq(from_actions[0].from_id(), "c0001")
  // 录制原请求 lookup（method-restore 用）
  let rec =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"h","target":"native","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
    #|{"t":"http","id":"c0001","input":{"method":"POST","url":"http://127.0.0.1:$PORT/posts","headers":{"content-type":"application/json"},"body":"{\"title\":\"a\"}"},"expect":{"status":201}}
  match @model.http_recording_request(rec, "c0001") {
    Some(orig) => {
      assert_eq(orig.request_method(), "POST")
      assert_eq(orig.url(), "http://127.0.0.1:$PORT/posts")
      assert_eq(orig.body(), "{\"title\":\"a\"}")
    }
    None => assert_true(false)
  }
  match @model.http_recording_request(rec, "nope") {
    Some(_) => assert_true(false)
    None => assert_true(true)
  }
}

///|
test "RD-08 HTTP reduction@1 形状：kind=http + 请求形状 source/reduced/steps" {
  let src = @model.HttpReduceRequest::new(
    "OPTIONS",
    "http://127.0.0.1:$PORT/posts/__fuzz__",
    [("x-a", "1")],
    "{\"title\":\"a\"}",
  )
  let reduced = @model.HttpReduceRequest::new(
    "POST",
    "http://127.0.0.1:$PORT/posts",
    [],
    "",
  )
  let json = @model.http_reduction_json(
    unit="u",
    source=src,
    reduced~,
    diverges=true,
    confirmed=true,
    evaluations=3,
    budget=10,
    budget_exhausted=false,
    steps=[("body-shrink", reduced, true)],
  )
  let text = json.stringify()
  assert_true(text.contains("\"schema\":\"moonbit-anything/reduction@1\""))
  assert_true(text.contains("\"kind\":\"http\""))
  assert_true(text.contains("\"method\":\"POST\""))
  assert_true(text.contains("\"reduced\""))
  assert_true(text.contains("\"body-shrink\""))
  assert_true(text.contains("\"confirmed\":true"))
}
