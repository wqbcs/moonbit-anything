///|
fn header_line(unit : String, target : String) -> String {
  "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"" +
  unit +
  "\",\"target\":\"" +
  target +
  "\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
}

///|
fn call_line(id : String, expect : String) -> String {
  // W50 / RF-13：测试夹具默认补 "exit":0（显式给出 exit 时保留），使 call 动作满足 expect.exit 必填
  let ensured = if expect.contains("\"exit\"") {
    expect
  } else if expect == "{}" {
    "{\"exit\":0}"
  } else {
    "{\"exit\":0," + expect[1:].to_owned()
  }
  "{\"t\":\"call\",\"id\":\"" +
  id +
  "\",\"input\":{},\"expect\":" +
  ensured +
  "}"
}

///|
fn obj1(key : String, value : Json) -> Json {
  let m : Map[String, Json] = Map([])
  m[key] = value
  Json::object(m)
}

///|
fn call_line_json(id : String, expect : Json) -> String {
  let m : Map[String, Json] = Map([])
  m["t"] = Json::string("call")
  m["id"] = Json::string(id)
  m["input"] = Json::object(Map([]))
  // W50 / RF-13：测试夹具默认补 "exit":0（显式给出 exit 时保留）
  let ensured = match expect {
    Object(map) =>
      if map.get("exit") is Some(_) {
        expect
      } else {
        let copy : Map[String, Json] = Map([])
        copy["exit"] = Json::number(0.0)
        for entry in map {
          copy[entry.0] = entry.1
        }
        Json::object(copy)
      }
    _ => expect
  }
  m["expect"] = ensured
  Json::object(m).stringify()
}

///|
test "diff 相同录制无差异" {
  let left : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"exit\":0}"),
  ]
  let right : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"exit\":0}"),
  ]
  assert_eq(@model.diff_recordings(left, right).length(), 0)
}

///|
test "diff 字段变化给出 body-field 与路径" {
  let left : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"status\":200,\"body\":{\"title\":\"a\"}}"),
  ]
  let right : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"status\":200,\"body\":{\"title\":\"b\"}}"),
  ]
  let diffs = @model.diff_recordings(left, right)
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].case_id(), "c0001")
  assert_eq(diffs[0].kind().to_string(), "body-field")
  assert_eq(diffs[0].fields().length(), 1)
  assert_eq(diffs[0].fields()[0].path(), "$.body.title")
}

///|
test "diff 录制缺少动作时报告 missing" {
  let left : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{}"),
    call_line("c0002", "{}"),
  ]
  let right : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{}"),
  ]
  let diffs = @model.diff_recordings(left, right)
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].case_id(), "c0002")
  assert_eq(diffs[0].kind().to_string(), "missing")
}

///|
test "diff 端口多出动作时报告 extra" {
  let left : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{}"),
  ]
  let right : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{}"),
    call_line("c0002", "{}"),
  ]
  let diffs = @model.diff_recordings(left, right)
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].case_id(), "c0002")
  assert_eq(diffs[0].kind().to_string(), "extra")
}

///|
test "VR-25 跨 target 比对直接报错" {
  let status = try {
    let _ = @model.diff_recordings(
      [header_line("hello", "js"), call_line("c0001", "{}")],
      [header_line("hello", "native"), call_line("c0001", "{}")],
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "diff unit 不一致必须报错" {
  let status = try {
    let _ = @model.diff_recordings(
      [header_line("a", "js"), call_line("c0001", "{}")],
      [header_line("b", "js"), call_line("c0001", "{}")],
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "退出码差异必须报 exit（VR-14 硬失败）" {
  let left : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"exit\":0}"),
  ]
  let right : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"exit\":1}"),
  ]
  let diffs = @model.diff_recordings(left, right)
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].kind().to_string(), "exit")
}

///|
test "stdout 差异报 stdout（不对 body-field 误分类）" {
  let base : Array[String] = [header_line("hello", "js")]
  let one : Array[String] = base +
    [call_line_json("c0001", obj1("stdout", Json::string("ab")))]
  let two : Array[String] = base +
    [call_line_json("c0001", obj1("stdout", Json::string("ac")))]
  let diffs = @model.diff_recordings(one, two)
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].kind().to_string(), "stdout")
  assert_eq(diffs[0].fields()[0].path(), "$.stdout")
}

///|
test "RF-30 native target 下禁用 $null 等哨兵" {
  let status = try {
    let _ = @model.diff_recordings(
      [
        header_line("hello", "native"),
        call_line("c0001", "{\"value\":{\"$null\":true}}"),
      ],
      [
        header_line("hello", "native"),
        call_line("c0001", "{\"value\":{\"$null\":true}}"),
      ],
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "RF-11 diff 入口也必须拒绝未知 t" {
  let status = try {
    let _ = @model.diff_recordings(
      [
        header_line("hello", "js"),
        "{\"t\":\"panic\",\"id\":\"c0001\",\"expect\":{}}",
      ],
      [
        header_line("hello", "js"),
        "{\"t\":\"panic\",\"id\":\"c0001\",\"expect\":{}}",
      ],
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "缺失的 stream 与空串等价（driver 总会写 stderr:）" {
  let expected : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"exit\":0,\"stdout\":\"ok\"}"),
  ]
  let observed : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"exit\":0,\"stdout\":\"ok\",\"stderr\":\"\"}"),
  ]
  assert_eq(@model.diff_recordings(expected, observed).length(), 0)
}

///|
test "VR-01 第 8 步：易变 HTTP 头不算差异" {
  let expected : Array[String] = [
    header_line("hello", "js"),
    call_line(
      "c0001", "{\"status\":200,\"headers\":{\"date\":\"A\",\"content-type\":\"application/json\"}}",
    ),
  ]
  let observed : Array[String] = [
    header_line("hello", "js"),
    call_line(
      "c0001", "{\"status\":200,\"headers\":{\"date\":\"B\",\"content-type\":\"application/json\"}}",
    ),
  ]
  assert_eq(@model.diff_recordings(expected, observed).length(), 0)
}

///|
test "VR-01 第 8 步：非易变头仍然比对" {
  let expected : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"headers\":{\"content-type\":\"application/json\"}}"),
  ]
  let observed : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"headers\":{\"content-type\":\"text/plain\"}}"),
  ]
  let diffs = @model.diff_recordings(expected, observed)
  assert_true(diffs.length() > 0)
}

///|
fn header_time() -> String {
  "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"},\"nondeterministic\":[\"time\"]}"
}

///|
test "VR-01 第 6 步：声明 time 非确定后时间戳差异不算差异" {
  let expected : Array[String] = [
    header_time(),
    call_line("c0001", "{\"stdout\":\"at 2026-01-01T00:00:01\"}"),
  ]
  let observed : Array[String] = [
    header_time(),
    call_line("c0001", "{\"stdout\":\"at 2026-01-01T00:00:02\"}"),
  ]
  assert_eq(@model.diff_recordings(expected, observed).length(), 0)
}

///|
test "VR-01 第 6 步：未声明 time 时时间戳差异必须报出" {
  let expected : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"stdout\":\"at 2026-01-01T00:00:01\"}"),
  ]
  let observed : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"stdout\":\"at 2026-01-01T00:00:02\"}"),
  ]
  assert_true(@model.diff_recordings(expected, observed).length() > 0)
}

///|
test "VR-01 第 8 步：strict 下易变头差异必须报出" {
  let expected : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"headers\":{\"date\":\"A\"}}"),
  ]
  let observed : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"headers\":{\"date\":\"B\"}}"),
  ]
  assert_eq(@model.diff_recordings(expected, observed).length(), 0)
  assert_true(
    @model.diff_recordings(expected, observed, strict=true).length() > 0,
  )
}

///|
test "流字段 null 与空串等价" {
  let expected : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"exit\":0,\"stderr\":null}"),
  ]
  let observed : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"exit\":0,\"stderr\":\"\"}"),
  ]
  assert_eq(@model.diff_recordings(expected, observed).length(), 0)
}

///|
test "端口分配不同 handle 属行为差异，不得报格式错误" {
  let expected : Array[String] = [
    header_line("hello", "js"),
    "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"C\"},\"expect\":{\"ok\":true,\"handle\":\"h1\"}}",
    "{\"t\":\"method\",\"id\":\"c0002\",\"input\":{\"handle\":\"h1\",\"method\":\"m\"},\"expect\":{\"ok\":1}}",
  ]
  let observed : Array[String] = [
    header_line("hello", "js"),
    "{\"t\":\"ctor\",\"id\":\"c0001\",\"input\":{\"class\":\"C\"},\"expect\":{\"ok\":true,\"handle\":\"h2\"}}",
    "{\"t\":\"method\",\"id\":\"c0002\",\"input\":{\"handle\":\"h2\",\"method\":\"m\"},\"expect\":{\"ok\":1}}",
  ]
  let diffs = @model.diff_recordings(expected, observed) catch {
    _ => fail("diff_recordings failed")
  }
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].kind().to_string(), "body-field")
}

///|
test "VR-01 第 5 步：环境根已知时占位符与真实路径等价" {
  let expected : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"stdout\":\"$HOME/data/x\"}"),
  ]
  let observed : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"stdout\":\"/home/alice/data/x\"}"),
  ]
  let roots = @model.PathRoots::new("/home/alice", "", "")
  assert_eq(@model.diff_recordings(expected, observed, roots~).length(), 0)
}

///|
test "VR-37 error-missing：录制有错误、端口正常返回只产出 error-missing" {
  let hdr = header_line("u", "js")
  let expected : Array[String] = [
    hdr, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"error\":\"TypeError\"}}",
  ]
  let observed : Array[String] = [
    hdr, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\"}}",
  ]
  let diffs = @model.diff_recordings(expected, observed) catch {
    _ => fail("diff failed")
  }
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].kind().to_string(), "error-missing")
  assert_eq(diffs[0].fields()[0].path(), "$.error")
  assert_eq(diffs[0].fields()[0].expected(), "\"TypeError\"")
  assert_eq(diffs[0].fields()[0].actual(), "<absent>")
}

///|
test "VR-37 error：端口抛错而录制未抛；类别不同归类 error；相同 error 继续比其它键" {
  let hdr = header_line("u", "js")
  // 端口抛错而录制正常返回
  let expected : Array[String] = [
    hdr, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let observed : Array[String] = [
    hdr, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"error\":\"RangeError\"}}",
  ]
  let diffs = @model.diff_recordings(expected, observed) catch {
    _ => fail("diff failed")
  }
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].kind().to_string(), "error")
  assert_eq(diffs[0].fields()[0].actual(), "\"RangeError\"")
  // 两侧 error 类别不同 → error，字段为两值
  let expected2 : Array[String] = [
    hdr, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"error\":\"TypeError\"}}",
  ]
  let observed2 : Array[String] = [
    hdr, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"error\":\"RangeError\"}}",
  ]
  let diffs2 = @model.diff_recordings(expected2, observed2) catch {
    _ => fail("diff failed")
  }
  assert_eq(diffs2.length(), 1)
  assert_eq(diffs2[0].kind().to_string(), "error")
  assert_eq(diffs2[0].fields()[0].path(), "$.error")
  // 相同 error + stdout 不同 → 继续比较并报 stdout
  let expected3 : Array[String] = [
    hdr, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"error\":\"TypeError\",\"stdout\":\"a\"}}",
  ]
  let observed3 : Array[String] = [
    hdr, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"error\":\"TypeError\",\"stdout\":\"b\"}}",
  ]
  let diffs3 = @model.diff_recordings(expected3, observed3) catch {
    _ => fail("diff failed")
  }
  assert_eq(diffs3.length(), 1)
  assert_eq(diffs3[0].kind().to_string(), "stdout")
}

///|
test "VR-03 / CS-50：--strict 保留第 5 步路径占位符，但关闭其它归一化" {
  let expected : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"stdout\":\"$ROOT/out.txt\\n\"}"),
  ]
  let observed : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"stdout\":\"/proj/out.txt\\n\"}"),
  ]
  let roots = @model.PathRoots::new("", "/proj", "")
  assert_eq(
    @model.diff_recordings(expected, observed, roots~, strict=true).length(),
    0,
  )
  // 非第 5 步的差异（行尾空格）在 strict 下仍必须报出；非 strict 则被归一
  let observed_spaced : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"stdout\":\"/proj/out.txt \\n\"}"),
  ]
  assert_true(
    @model.diff_recordings(expected, observed_spaced, roots~, strict=true).length() >
    0,
  )
  assert_eq(
    @model.diff_recordings(expected, observed_spaced, roots~).length(),
    0,
  )
}

///|
test "CS-50：JSON 字符串叶子（files/body）同样归一路径占位符" {
  let expected : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"files\":{\"out.txt\":\"$ROOT/out.txt\"}}"),
  ]
  let observed : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"files\":{\"out.txt\":\"/proj/out.txt\"}}"),
  ]
  let roots = @model.PathRoots::new("", "/proj", "")
  assert_eq(@model.diff_recordings(expected, observed, roots~).length(), 0)
  assert_eq(
    @model.diff_recordings(expected, observed, roots~, strict=true).length(),
    0,
  )
}

///|
test "VR-01 第 7 步：声明 elapsed/memory 时耗时内存数字可等价；strict 不归一" {
  let hdr_nondet = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"},\"nondeterministic\":[\"elapsed\",\"memory\"]}"
  let expected : Array[String] = [
    hdr_nondet,
    call_line("c0001", "{\"stdout\":\"took 12ms mem 64MB\\n\"}"),
  ]
  let observed : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"stdout\":\"took 7 ms mem 128mb\\n\"}"),
  ]
  assert_eq(@model.diff_recordings(expected, observed).length(), 0)
  assert_true(
    @model.diff_recordings(expected, observed, strict=true).length() > 0,
  )
  let undeclared : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"stdout\":\"took 12ms mem 64MB\\n\"}"),
  ]
  assert_true(@model.diff_recordings(undeclared, observed).length() > 0)
  // JSON 字符串叶子同样按声明归一
  let expected_json : Array[String] = [
    hdr_nondet,
    call_line("c0001", "{\"files\":{\"log.txt\":\"at 12ms mem 64mb\"}}"),
  ]
  let observed_json : Array[String] = [
    header_line("hello", "js"),
    call_line("c0001", "{\"files\":{\"log.txt\":\"at 3ms mem 9mb\"}}"),
  ]
  assert_eq(@model.diff_recordings(expected_json, observed_json).length(), 0)
}

///|
test "W45 / VR-06/07/08：错误类别映射与 message 比对" {
  let hdr = header_line("hello", "js")
  let expected : Array[String] = [
    hdr,
    call_line("c0001", "{\"error\":\"TypeError\"}"),
  ]
  let observed : Array[String] = [
    hdr,
    call_line("c0001", "{\"error\":\"InvalidArgument\"}"),
  ]
  assert_eq(@model.diff_recordings(expected, observed).length(), 0)
  let bad : Array[String] = [
    hdr,
    call_line("c0001", "{\"error\":\"RangeError\"}"),
  ]
  let diffs = @model.diff_recordings(expected, bad) catch {
    _ => fail("diff_recordings failed")
  }
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].kind().to_string(), "error")
  let unknown_a : Array[String] = [
    hdr,
    call_line("c0001", "{\"error\":\"FooError\"}"),
  ]
  let unknown_b : Array[String] = [
    hdr,
    call_line("c0001", "{\"error\":\"BarError\"}"),
  ]
  assert_eq(@model.diff_recordings(unknown_a, unknown_b).length(), 0)
  let obj_a : Array[String] = [
    hdr,
    call_line(
      "c0001", "{\"error\":{\"type\":\"TypeError\",\"message\":\"boom\"}}",
    ),
  ]
  let obj_b : Array[String] = [
    hdr,
    call_line(
      "c0001", "{\"error\":{\"type\":\"InvalidArgument\",\"message\":\"different\"}}",
    ),
  ]
  assert_eq(@model.diff_recordings(obj_a, obj_b).length(), 0)
  assert_true(@model.diff_recordings(obj_a, obj_b, strict=true).length() > 0)
}

///|
test "W49 / VR-08：--strict 只比对错误 message 的首个断言片段" {
  let hdr = header_line("hello", "js")
  let expected : Array[String] = [
    hdr,
    call_line(
      "c0001", "{\"error\":{\"type\":\"TypeError\",\"message\":\"sum failed\\n  at foo (a.js:1)\"}}",
    ),
  ]
  let same_segment : Array[String] = [
    hdr,
    call_line(
      "c0001", "{\"error\":{\"type\":\"InvalidArgument\",\"message\":\"  sum   failed\\n stack B\"}}",
    ),
  ]
  assert_eq(@model.diff_recordings(expected, same_segment).length(), 0)
  assert_eq(
    @model.diff_recordings(expected, same_segment, strict=true).length(),
    0,
  )
  let leading_blank : Array[String] = [
    hdr,
    call_line(
      "c0001", "{\"error\":{\"type\":\"TypeError\",\"message\":\"\\n\\n  sum failed\\nother\"}}",
    ),
  ]
  assert_eq(
    @model.diff_recordings(expected, leading_blank, strict=true).length(),
    0,
  )
  let different : Array[String] = [
    hdr,
    call_line(
      "c0001", "{\"error\":{\"type\":\"TypeError\",\"message\":\"other failure\\nsum failed\"}}",
    ),
  ]
  assert_eq(@model.diff_recordings(expected, different).length(), 0)
  assert_true(
    @model.diff_recordings(expected, different, strict=true).length() > 0,
  )
}
