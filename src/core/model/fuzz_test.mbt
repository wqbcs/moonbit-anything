///|
fn fuzz_recording() -> Array[String] {
  [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[\"a\",\"b\"],\"stdin\":\"x\"},\"expect\":{}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{}}",
  ]
}

///|
test "fuzz plan 每个 action 生成 per_input 个变体" {
  let plan = @model.build_fuzz_plan(fuzz_recording(), per_input=2) catch {
    _ => ""
  }
  let parsed = @json.parse(plan.clamped_view())
  match parsed {
    Object(root) =>
      match root.get("items") {
        Some(Array(items)) => assert_eq(items.length(), 4)
        _ => assert_true(false)
      }
    _ => assert_true(false)
  }
  assert_true(plan.contains("moonbit-anything/input-set@1"))
  assert_true(plan.contains("\"from\": \"c0001\""))
  assert_true(plan.contains("c9"))
}

///|
test "fuzz plan 的变异是确定性的" {
  let a = @model.build_fuzz_plan(fuzz_recording(), per_input=2) catch {
    _ => ""
  }
  let b = @model.build_fuzz_plan(fuzz_recording(), per_input=2) catch {
    _ => ""
  }
  assert_eq(a, b)
}

///|
test "per_input 非法时返回 Usage" {
  let status = try {
    let _ = @model.build_fuzz_plan(fuzz_recording(), per_input=0)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 2)
}

///|
test "RF-47 / CS-37 HTTP 录制生成变异计划：配方确定、headers 透传、id 满足 RF-10" {
  let http_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"h\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"http\",\"id\":\"c0001\",\"input\":{\"method\":\"POST\",\"url\":\"http://127.0.0.1:$PORT/posts\",\"headers\":{\"content-type\":\"application/json\"},\"body\":\"{\\\"title\\\":\\\"a\\\"}\"},\"expect\":{\"status\":201}}",
  ]
  let plan = @model.build_fuzz_plan(http_recording, per_input=4) catch {
    _ => ""
  }
  let items = @model.parse_http_plan_actions(plan) catch { _ => [] }
  assert_eq(items.length(), 4)
  assert_eq(items[0].request_method(), "POST")
  assert_eq(items[0].request_url(), "http://127.0.0.1:$PORT/posts")
  assert_eq(items[0].request_headers(), [("content-type", "application/json")])
  // mode 0：请求体加 x
  assert_true(plan.contains("\"body\": \"{\\\"title\\\":\\\"a\\\"}x\""))
  // mode 1：删请求体末字符
  assert_true(plan.contains("\"body\": \"{\\\"title\\\":\\\"a\\\"\""))
  // mode 2：URL 追加 /__fuzz__，请求体保持原样
  assert_eq(items[2].request_url(), "http://127.0.0.1:$PORT/posts/__fuzz__")
  // mode 3：方法改 OPTIONS 且体置空
  assert_eq(items[3].request_method(), "OPTIONS")
  assert_eq(items[3].request_body_bytes().length(), 0)
  assert_true(plan.contains("\"id\": \"c9013\""))
  // 确定性
  let again = @model.build_fuzz_plan(http_recording, per_input=4) catch {
    _ => ""
  }
  assert_eq(plan, again)
}

///|
test "CS-35 / CS-37 fuzz 仅支持 call 或 http：stateful / 混合动作明确 InvalidFormat（4）" {
  let stateful_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"s\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"T\"},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
  ]
  let stateful_code = try {
    ignore(@model.build_fuzz_plan(stateful_recording, per_input=1))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(stateful_code, 4)
  let mixed_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"m\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[]},\"expect\":{\"exit\":0}}",
    "{\"t\":\"http\",\"id\":\"c0002\",\"input\":{\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"},\"expect\":{\"status\":200}}",
  ]
  let mixed_code = try {
    ignore(@model.build_fuzz_plan(mixed_recording, per_input=1))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(mixed_code, 4)
}
