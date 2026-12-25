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
