///|
fn fuzz_recording() -> Array[String] {
  [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[\"a\",\"b\"],\"stdin\":\"x\"},\"expect\":{\"exit\":0}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0}}",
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
test "CS-35 / RF-45 / RF-49 fuzz 支持 stateful：ctor/method 计划项按配方变异；混合动作仍 InvalidFormat（4）" {
  let stateful_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"s\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"T\",\"args\":[\"a\"]},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
    "{\"t\":\"method\",\"id\":\"c0002\",\"input\":{\"handle\":\"h1\",\"method\":\"add\",\"args\":[\"x\"]},\"expect\":{\"ok\":1}}",
  ]
  let plan = @model.build_fuzz_plan(stateful_recording, per_input=4) catch {
    _ => ""
  }
  let parsed = @json.parse(plan.clamped_view()) catch {
    _ => fail("plan must be JSON")
  }
  guard parsed is { "items": Array(items), .. } else { fail("items") }
  assert_eq(items.length(), 8)
  guard items[0]
    is {
      "id": String(id0),
      "from": String(from0),
      "kind": String(kind0),
      "op": String(op0),
      "class": String(class0),
      "args": Array(args0),
      "variant": Number(v0, ..),
      ..
    } else {
    fail("item 0 shape")
  }
  assert_eq(id0, "c9010")
  assert_eq(from0, "c0001")
  assert_eq(kind0, "stateful")
  assert_eq(op0, "ctor")
  assert_eq(class0, "T__fuzz__")
  assert_eq(args0.length(), 1)
  assert_eq(v0.to_int(), 0)
  guard items[1] is { "class": String(class1), "args": Array(args1), .. } else {
    fail("item 1 shape")
  }
  assert_eq(class1, "T")
  guard args1[0] is String(arg1) else { fail("arg1") }
  assert_eq(arg1, "ax")
  guard items[2] is { "args": Array(args2), .. } else { fail("item 2 shape") }
  assert_eq(args2.length(), 0)
  guard items[3] is { "args": Array(args3), .. } else { fail("item 3 shape") }
  assert_eq(args3.length(), 2)
  guard items[4]
    is {
      "id": String(id4),
      "op": String(op4),
      "handle": String(h4),
      "method": String(m4),
      "args": Array(a4),
      ..
    } else {
    fail("item 4 shape")
  }
  assert_eq(id4, "c9020")
  assert_eq(op4, "method")
  assert_eq(h4, "h1")
  assert_eq(m4, "add__fuzz__")
  assert_eq(a4.length(), 1)
  guard items[7]
    is { "handle": String(h7), "method": String(m7), "args": Array(a7), .. } else {
    fail("item 7 shape")
  }
  assert_eq(h7, "h1__fuzz__")
  assert_eq(m7, "add")
  assert_eq(a7.length(), 1)
  // 同一录制：空 args 的 method 在 v1 → ["x"]、v2 → [""]
  let empty_args_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"s\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"method\",\"id\":\"c0001\",\"input\":{\"handle\":\"h1\",\"method\":\"stats\",\"args\":[]},\"expect\":{\"ok\":true}}",
  ]
  let empty_plan = @model.build_fuzz_plan(empty_args_recording, per_input=4) catch {
    _ => ""
  }
  let empty_parsed = @json.parse(empty_plan.clamped_view()) catch {
    _ => fail("plan must be JSON")
  }
  guard empty_parsed is { "items": Array(empty_items), .. } else {
    fail("items")
  }
  guard empty_items[1] is { "args": Array(ea1), .. } else { fail("ea1") }
  guard ea1[0] is String(ea1s) else { fail("ea1s") }
  assert_eq(ea1s, "x")
  guard empty_items[2] is { "args": Array(ea2), .. } else { fail("ea2") }
  guard ea2[0] is String(ea2s) else { fail("ea2s") }
  assert_eq(ea2s, "")
  // 混合（call + stateful）→ 4
  let mixed_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"m\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[]},\"expect\":{\"exit\":0}}",
    "{\"t\":\"ctor\",\"id\":\"c0002\",\"input\":{\"class\":\"T\"},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
  ]
  let mixed_code = try {
    ignore(@model.build_fuzz_plan(mixed_recording, per_input=1))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(mixed_code, 4)
}

///|
test "W66 / CS-71 build_fuzz_plan 继承源动作的 cwd 与非空 env" {
  let recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"w\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[\"a\"],\"stdin\":\"\",\"cwd\":\"work/sub\",\"env\":{\"B\":\"2\",\"A\":\"1\"}},\"expect\":{\"exit\":0}}",
  ]
  let plan = @model.build_fuzz_plan(recording, per_input=2) catch {
    _ => fail("build_fuzz_plan failed")
  }
  let items = @model.parse_plan_items(plan) catch { _ => fail("parse failed") }
  assert_eq(items.length(), 2)
  assert_eq(items[0].cwd(), "work/sub")
  assert_eq(items[0].env().get("A"), Some("1"))
  assert_eq(items[0].env().get("B"), Some("2"))
  assert_eq(items[1].cwd(), "work/sub")
  // env key 序确定性（排序：A 在 B 前）
  let pos_a = plan.find("\"A\": \"1\"")
  let pos_b = plan.find("\"B\": \"2\"")
  assert_true(plan.contains("\"env\": {"))
  match (pos_a, pos_b) {
    (Some(a), Some(b)) => assert_true(a < b)
    _ => fail("env keys missing")
  }
  // 无 cwd/env 的源动作不产生这两键
  let plain : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"w\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{\"argv\":[]},\"expect\":{\"exit\":0}}",
  ]
  let plain_plan = @model.build_fuzz_plan(plain, per_input=1) catch {
    _ => fail("build_fuzz_plan failed")
  }
  assert_true(!plain_plan.contains("\"cwd\""))
  assert_true(!plain_plan.contains("\"env\""))
}

///|
test "W98 / CS-103 call fuzz 配方扩展为 6 变体；HTTP 配方按 variant % 6 回绕" {
  let call_plan = @model.build_fuzz_plan(fuzz_recording(), per_input=6) catch {
    _ => ""
  }
  guard @json.parse(call_plan.clamped_view())
    is { "items": Array(call_items), .. } else {
    fail("call items")
  }
  assert_eq(call_items.length(), 12)
  assert_true(call_plan.contains("\"variant\": 4"))
  assert_true(call_plan.contains("\"__fuzz__\""))
  assert_true(call_plan.contains("\"variant\": 5"))
  let http_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"h\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"http\",\"id\":\"c0001\",\"input\":{\"method\":\"POST\",\"url\":\"http://127.0.0.1:$PORT/posts\",\"headers\":{\"content-type\":\"application/json\"},\"body\":\"{\\\"title\\\":\\\"a\\\"}\"},\"expect\":{\"status\":201}}",
  ]
  let http_plan = @model.build_fuzz_plan(http_recording, per_input=7) catch {
    _ => ""
  }
  let http_items = @model.parse_http_plan_actions(http_plan) catch { _ => [] }
  assert_eq(http_items.length(), 7)
  // variant=6 回绕到 mode 0：方法/URL 不变、请求体加 x（13+1=14 字节）
  assert_eq(http_items[6].request_method(), "POST")
  assert_eq(http_items[6].request_url(), "http://127.0.0.1:$PORT/posts")
  assert_eq(http_items[6].request_body_bytes().length(), 14)
}

///|
test "W99 / CS-104 stateful 配方扩展为 6 变体：args 置空与追加空对象、variant 6 回绕" {
  let stateful_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"s\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"T\",\"args\":[\"a\"]},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
    "{\"t\":\"method\",\"id\":\"c0002\",\"input\":{\"handle\":\"h1\",\"method\":\"add\",\"args\":[\"x\"]},\"expect\":{\"ok\":1}}",
  ]
  let plan = @model.build_fuzz_plan(stateful_recording, per_input=6) catch {
    _ => ""
  }
  guard @json.parse(plan.clamped_view()) is { "items": Array(items), .. } else {
    fail("items")
  }
  assert_eq(items.length(), 12)
  guard items[4] is { "args": Array(a4), .. } else { fail("item 4") }
  assert_eq(a4.length(), 0)
  guard items[5] is { "args": Array(a5), .. } else { fail("item 5") }
  assert_eq(a5.length(), 2)
  guard a5[1] is Object(_) else { fail("item 5 object arg") }
  guard items[10] is { "args": Array(m4), .. } else { fail("item 10") }
  assert_eq(m4.length(), 0)
  guard items[11] is { "args": Array(m5), .. } else { fail("item 11") }
  assert_eq(m5.length(), 2)
  guard m5[1] is Object(_) else { fail("item 11 object arg") }
  // variant 6 回绕到 mode 0（ctor class 追加 __fuzz__）
  let plan7 = @model.build_fuzz_plan(stateful_recording, per_input=7) catch {
    _ => ""
  }
  guard @json.parse(plan7.clamped_view()) is { "items": Array(items7), .. } else {
    fail("items7")
  }
  guard items7[6] is { "class": String(c6), .. } else { fail("item 12") }
  assert_eq(c6, "T__fuzz__")
}

///|
test "W100 / CS-105 HTTP 配方扩展为 6 变体：查询参数与 body __fuzz__" {
  let http_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"h\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"http\",\"id\":\"c0001\",\"input\":{\"method\":\"POST\",\"url\":\"http://127.0.0.1:$PORT/posts\",\"headers\":{\"content-type\":\"application/json\"},\"body\":\"{\\\"title\\\":\\\"a\\\"}\"},\"expect\":{\"status\":201}}",
  ]
  let plan = @model.build_fuzz_plan(http_recording, per_input=6) catch {
    _ => ""
  }
  let items = @model.parse_http_plan_actions(plan) catch { _ => [] }
  assert_eq(items.length(), 6)
  // variant 4：查询参数追加 __fuzz__=1，方法/请求体不变
  assert_eq(items[4].request_method(), "POST")
  assert_eq(items[4].request_url(), "http://127.0.0.1:$PORT/posts?__fuzz__=1")
  assert_eq(items[4].request_body_bytes().length(), 13)
  // variant 5：请求体替换为 __fuzz__，方法/URL 不变
  assert_eq(items[5].request_method(), "POST")
  assert_eq(items[5].request_url(), "http://127.0.0.1:$PORT/posts")
  assert_eq(items[5].request_body_bytes().length(), 8)
  // 已有查询串时用 & 追加
  let query_recording : Array[String] = [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"h\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}",
    "{\"t\":\"http\",\"id\":\"c0001\",\"input\":{\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/posts?x=1\",\"body\":\"\"},\"expect\":{\"status\":200}}",
  ]
  let query_plan = @model.build_fuzz_plan(query_recording, per_input=5) catch {
    _ => ""
  }
  let query_items = @model.parse_http_plan_actions(query_plan) catch { _ => [] }
  assert_eq(query_items.length(), 5)
  assert_eq(
    query_items[4].request_url(),
    "http://127.0.0.1:$PORT/posts?x=1&__fuzz__=1",
  )
}
