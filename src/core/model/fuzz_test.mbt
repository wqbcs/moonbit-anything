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
test "CS-35 fuzz 仅支持 call 录制：http / stateful 动作明确 InvalidFormat（4）" {
  let http_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"h\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"http\",\"id\":\"c0001\",\"input\":{\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"},\"expect\":{\"status\":200}}",
  ]
  let http_code = try {
    ignore(@model.build_fuzz_plan(http_recording, per_input=1))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(http_code, 4)
  let stateful_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"s\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"T\"},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
  ]
  let ctor_code = try {
    ignore(@model.build_fuzz_plan(stateful_recording, per_input=1))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(ctor_code, 4)
}
