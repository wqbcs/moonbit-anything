///|
test "CS-43 / IX-01…IX-03：种子（数组 + 对象形状）→ input-set@1，id 顺序、字段透传" {
  let seed =
    #|["--help"]
    #|{"argv":["greet","world"],"stdin":"hi\n","cwd":"sub","env":{"TZ":"UTC"}}
    #|{"stdin":"plain"}
  let (text, count) = @model.seed_to_input_set(seed, unit="from-tests")
  assert_eq(count, 3)
  let parsed = @json.parse(text) catch { _ => fail("seed output must be JSON") }
  guard parsed
    is {
      "schema": String(schema),
      "unit": String(unit),
      "items": Array(items),
      ..
    } else {
    fail("unexpected input-set shape")
  }
  assert_eq(schema, "moonbit-anything/input-set@1")
  assert_eq(unit, "from-tests")
  assert_eq(items.length(), 3)
  guard items[0]
    is {
      "id": String(id0),
      "kind": String(kind0),
      "argv": Array(argv0),
      "stdin": String(stdin0),
      ..
    } else {
    fail("item 0 shape")
  }
  assert_eq(id0, "i0001")
  assert_eq(kind0, "argv")
  assert_eq(argv0.length(), 1)
  guard argv0[0] is String(arg) else { fail("argv0[0]") }
  assert_eq(arg, "--help")
  assert_eq(stdin0, "")
  guard items[1]
    is {
      "id": String(id1),
      "argv": Array(argv1),
      "stdin": String(stdin1),
      "cwd": String(cwd1),
      "env": Object(env1),
      ..
    } else {
    fail("item 1 shape")
  }
  assert_eq(id1, "i0002")
  assert_eq(argv1.length(), 2)
  assert_eq(stdin1, "hi\n")
  assert_eq(cwd1, "sub")
  assert_eq(env1.length(), 1)
  guard items[2]
    is { "id": String(id2), "argv": Array(argv2), "stdin": String(stdin2), .. } else {
    fail("item 2 shape")
  }
  assert_eq(id2, "i0003")
  assert_eq(argv2.length(), 0)
  assert_eq(stdin2, "plain")
  // 往返：生成的 input-set 必须被 record --inputs 使用的转换器接受
  let plan = @model.input_set_to_plan_text(text, unit="from-tests") catch {
    _ => fail("input-set must be accepted by input_set_to_plan_text")
  }
  assert_true(plan.contains("\"id\":\"c0001\""))
  assert_true(plan.contains("\"id\":\"c0003\""))
}

///|
test "CS-43 / IX-02：种子非法输入一律 InvalidFormat（4），错误带行号" {
  let cases : Array[(String, String)] = [
    ("", "种子为空"),
    ("\n\n", "种子为空"),
    ("[\"--help\"]\n\n[\"--version\"]", "空行非法"),
    ("not json", "不是合法 JSON"),
    ("{\"argv\":\"--help\"}", "argv 必须是字符串数组"),
    ("{\"argv\":[1]}", "argv 元素必须是字符串"),
    ("{\"stdin\":5}", "stdin 必须是字符串"),
    ("{\"cwd\":[]}", "cwd 必须是字符串"),
    ("{\"env\":[]}", "env 必须是对象"),
    ("{\"env\":{\"TZ\":1}}", "env 值必须是字符串"),
    ("{\"expect\":{\"exit\":0}}", "未知字段 expect"),
    ("{\"stdout\":\"ok\"}", "未知字段 stdout"),
    ("42", "每行必须是 argv 数组或对象"),
  ]
  for case in cases {
    let seed = case.0
    let expected = case.1
    let msg = try {
      ignore(@model.seed_to_input_set(seed, unit="u"))
      "<no-error>"
    } catch {
      err => {
        assert_eq(err.exit_code(), 4)
        err.message()
      }
    }
    assert_true(msg.contains(expected))
  }
  let empty_unit = try {
    ignore(@model.seed_to_input_set("[\"a\"]", unit=" "))
    "<no-error>"
  } catch {
    err => {
      assert_eq(err.exit_code(), 2)
      err.message()
    }
  }
  assert_true(empty_unit.contains("--unit"))
}

///|
test "CS-43 / IX-04：inputs@1 摘要字段" {
  let json = @model.inputs_report_json(unit="u", items=3, out="in.json")
  guard json
    is {
      "schema": String(schema),
      "unit": String(unit),
      "items": Number(items, ..),
      "out": String(out),
      ..
    } else {
    fail("inputs@1 shape")
  }
  assert_eq(schema, "moonbit-anything/inputs@1")
  assert_eq(unit, "u")
  assert_eq(items.to_int(), 3)
  assert_eq(out, "in.json")
}

///|
test "W102 / CS-107 stateful 种子 → input-set@1（ctor/method/args 透传；混用与非法拒绝）" {
  let seed =
    #|{"op":"ctor","class":"TextStats","args":["\t"]}
    #|{"op":"method","handle":"h1","method":"add","args":[]}
    #|{"op":"method","handle":"h1","method":"stats"}
  let (text, count) = @model.seed_to_input_set(seed, unit="st") catch {
    _ => fail("stateful seed must convert")
  }
  assert_eq(count, 3)
  guard @json.parse(text.clamped_view())
    is { "items": Array(items), "unit": String(unit), .. } else {
    fail("input-set shape")
  }
  assert_eq(unit, "st")
  guard items[0]
    is {
      "id": String(id0),
      "kind": String(k0),
      "op": String(op0),
      "class": String(c0),
      "args": Array(a0),
      ..
    } else {
    fail("item 0")
  }
  assert_eq(id0, "i0001")
  assert_eq(k0, "stateful")
  assert_eq(op0, "ctor")
  assert_eq(c0, "TextStats")
  assert_eq(a0.length(), 1)
  guard items[1]
    is {
      "id": String(id1),
      "kind": String(k1),
      "op": String(op1),
      "handle": String(h1),
      "method": String(m1),
      "args": Array(a1),
      ..
    } else {
    fail("item 1")
  }
  assert_eq(id1, "i0002")
  assert_eq(k1, "stateful")
  assert_eq(op1, "method")
  assert_eq(h1, "h1")
  assert_eq(m1, "add")
  assert_eq(a1.length(), 0)
  guard items[2] is { "args": Array(a2), .. } else { fail("item 2") }
  assert_eq(a2.length(), 0)
  let plan = @model.input_set_to_plan_text(text, unit="st") catch {
    _ => fail("stateful input-set must be accepted")
  }
  assert_true(plan.contains("\"kind\":\"stateful\""))
  let cases : Array[(String, String)] = [
    ("[\"a\"]\n{\"op\":\"ctor\",\"class\":\"T\"}", "不能混用"),
    ("{\"op\":\"ctor\",\"class\":\"T\"}\n[\"a\"]", "不能混用"),
    ("{\"op\":\"nope\"}", "op 必须是 ctor 或 method"),
    ("{\"op\":\"ctor\"}", "需要非空 class"),
    ("{\"op\":\"method\",\"handle\":\"h1\"}", "需要非空 handle 与 method"),
    ("{\"op\":\"ctor\",\"class\":\"T\",\"args\":\"x\"}", "args 必须是数组"),
    (
      "{\"op\":\"ctor\",\"class\":\"T\",\"method\":\"x\"}", "未知字段 method",
    ),
  ]
  for case in cases {
    let msg = try {
      ignore(@model.seed_to_input_set(case.0, unit="u"))
      "<no-error>"
    } catch {
      err => {
        assert_eq(err.exit_code(), 4)
        err.message()
      }
    }
    assert_true(msg.contains(case.1))
  }
}

///|
/// W118 / CS-123：HTTP 种子形状 → input-set@1（kind=http，method/url/headers/body），
/// 可被 input_set_to_plan_text/parse_http_plan_actions 接受；混用/非法拒绝 4。
test "W118 / CS-123 http 种子 → input-set@1（字段透传、往返规划、混用/非法拒绝）" {
  let seed =
    #|{"kind":"http","method":"GET","url":"http://127.0.0.1:$PORT/posts"}
    #|{"kind":"http","method":"POST","url":"http://127.0.0.1:$PORT/posts","headers":{"content-type":"application/json"},"body":"{\"title\":\"a\"}"}
  let (text, count) = @model.seed_to_input_set(seed, unit="h") catch {
    _ => fail("http seed must convert")
  }
  assert_eq(count, 2)
  guard @json.parse(text.clamped_view()) is { "items": Array(items), .. } else {
    fail("input-set shape")
  }
  guard items[0]
    is {
      "id": String(id0),
      "kind": String(k0),
      "method": String(m0),
      "url": String(u0),
      ..
    } else {
    fail("item 0")
  }
  assert_eq(id0, "i0001")
  assert_eq(k0, "http")
  assert_eq(m0, "GET")
  assert_eq(u0, "http://127.0.0.1:$PORT/posts")
  guard items[1]
    is {
      "id": String(id1),
      "method": String(m1),
      "headers": Object(h1),
      "body": String(b1),
      ..
    } else {
    fail("item 1")
  }
  assert_eq(id1, "i0002")
  assert_eq(m1, "POST")
  assert_eq(h1.length(), 1)
  assert_eq(b1, "{\"title\":\"a\"}")
  let plan = @model.input_set_to_plan_text(text, unit="h") catch {
    _ => fail("http input-set must be accepted")
  }
  let actions = @model.parse_http_plan_actions(plan) catch { _ => [] }
  assert_eq(actions.length(), 2)
  assert_eq(actions[1].request_method(), "POST")
  let cases : Array[(String, String)] = [
    (
      "[\"a\"]\n{\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://x\"}", "不能混用",
    ),
    (
      "{\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://x\"}\n[\"a\"]", "不能混用",
    ),
    ("{\"kind\":\"http\",\"url\":\"http://x\"}", "需要非空 method 与 url"),
    ("{\"kind\":\"http\",\"method\":\"GET\"}", "需要非空 method 与 url"),
    (
      "{\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://x\",\"headers\":[]}",
      "headers 必须是对象",
    ),
    (
      "{\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://x\",\"headers\":{\"x\":1}}",
      "headers 值必须是字符串",
    ),
    (
      "{\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://x\",\"body\":1}", "body 必须是字符串",
    ),
    (
      "{\"kind\":\"http\",\"method\":\"GET\",\"url\":\"http://x\",\"extra\":1}",
      "未知字段 extra",
    ),
  ]
  for case in cases {
    let msg = try {
      ignore(@model.seed_to_input_set(case.0, unit="u"))
      "<no-error>"
    } catch {
      err => {
        assert_eq(err.exit_code(), 4)
        err.message()
      }
    }
    assert_true(msg.contains(case.1))
  }
}
