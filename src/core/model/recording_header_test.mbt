///|
/// 返回 0 表示解析成功，否则返回错误退出码
fn header_status(line : String) -> Int32 {
  try {
    let _ = @model.parse_header(line)
    0
  } catch {
    err => err.exit_code()
  }
}

///|
test "RF-06/RF-07 合法 header 解析成功" {
  let line = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{\"kind\":\"exec\",\"path\":\"dist/hello.js\"},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  assert_eq(header_status(line), 0)
  let header = @model.parse_header(line)
  assert_eq(header.unit(), "hello")
  assert_eq(header.target(), "js")
  assert_false(header.has_nondeterminism("time"))
}

///|
test "RF-06 缺少必填字段必须报 invalid-format" {
  let no_unit = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"target\":\"js\",\"entry\":{}}"
  assert_eq(header_status(no_unit), 4)
  let no_entry = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\"}"
  assert_eq(header_status(no_entry), 4)
}

///|
test "RF-07 不支持的 target 必须被拒" {
  let line = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"wasm\",\"entry\":{}}"
  assert_eq(header_status(line), 4)
}

///|
test "RF-08 缺 clock 且未声明 time 必须被拒" {
  let line = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{}}"
  assert_eq(header_status(line), 4)
  let declared = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"nondeterministic\":[\"time\"]}"
  assert_eq(header_status(declared), 0)
}

///|
test "RF-06 首行 t 必须是 header" {
  let line = "{\"t\":\"call\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{}}"
  assert_eq(header_status(line), 4)
}

///|
test "RF-06 非 JSON 行必须报 invalid-format" {
  assert_eq(header_status("not json"), 4)
  assert_eq(header_status("[]"), 4)
}

///|
test "RF-24/VC-03 未知主版本必须被拒" {
  let v2 = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@2\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  assert_eq(header_status(v2), 4)
  let junk = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1junk\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  assert_eq(header_status(junk), 4)
}

///|
test "RF-08 pins.clock 为 null 或空串视为缺失" {
  let null_clock = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":null}}"
  assert_eq(header_status(null_clock), 4)
  let empty_clock = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"  \"}}"
  assert_eq(header_status(empty_clock), 4)
}

///|
test "RF-08 pins 类型错误必须报错" {
  let pins_array = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":[1],\"nondeterministic\":[\"time\"]}"
  assert_eq(header_status(pins_array), 4)
}

///|
test "CS-52 --nondeterministic 解析：去重/规范顺序/非法 Usage" {
  assert_eq(
    @model.parse_nondeterministic_dimensions("memory, time,elapsed,time") catch {
      _ => []
    },
    ["time", "elapsed", "memory"],
  )
  assert_eq(
    @model.parse_nondeterministic_dimensions("time,elapsed,memory") catch {
      _ => []
    },
    ["time", "elapsed", "memory"],
  )
  let code_of = fn(raw : String) -> Int32 {
    let code = try {
      ignore(@model.parse_nondeterministic_dimensions(raw))
      0
    } catch {
      err => err.exit_code()
    }
    code
  }
  assert_eq(code_of("pid"), 2)
  assert_eq(code_of("time,,memory"), 2)
  assert_eq(code_of(""), 2)
  assert_true(
    @model.nondeterminism_matches(["time", "elapsed"], ["elapsed", "time"]),
  )
  assert_true(!@model.nondeterminism_matches(["time"], ["elapsed"]))
  assert_true(!@model.nondeterminism_matches([], ["time"]))
}

///|
test "RF-33 / CS-55：录制 header 与动作行读取容忍 UTF-8 BOM" {
  let bom_char = match (0xFEFF).to_char() {
    Some(ch) => ch
    None => fail("no BOM char")
  }
  let bom = String::from_array([bom_char])
  let header_line = bom +
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let header = @model.parse_header(header_line) catch {
    _ => fail("parse_header failed")
  }
  assert_eq(header.unit(), "hello")
  let action_line = bom +
    "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":0}}"
  let actions = @model.parse_actions([action_line]) catch {
    _ => fail("parse_actions failed")
  }
  assert_eq(actions.length(), 1)
}
