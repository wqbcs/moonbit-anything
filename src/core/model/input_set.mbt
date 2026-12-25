///|
/// CS-32 / RF-32：输入集（`input-set@1`）到内建回放器计划（`--plan`）的转换。
/// 输入集只含输入不含观测；`items[].id`（`iNNNN` 或 `cNNNN`）按生成顺序映射为录制的 `c0001…`。
/// 当前仅支持 `kind=argv`（其它 kind 明确报错，不静默跳过）。

///|
fn input_set_plan_id(index : Int32) -> String {
  let digits = index.to_string()
  let buf = StringBuilder()
  buf.write_char('c')
  let mut pad = 4 - digits.length()
  while pad > 0 {
    buf.write_char('0')
    pad = pad - 1
  }
  buf.write_string(digits)
  buf.to_string()
}

///|
fn input_set_id_valid(id : String) -> Bool {
  if id.length() < 5 {
    return false
  }
  match id.get_char(0) {
    Some(c) => if c != 'i' && c != 'c' { return false }
    None => return false
  }
  let mut i = 1
  while i < id.length() {
    match id.get_char(i) {
      Some(c) => if !c.is_ascii_digit() { return false }
      None => return false
    }
    i = i + 1
  }
  true
}

///|
/// 把 input-set 文本转为内建回放器的 plan 文本（id 重编号为 `c0001…`，按 items 顺序）。
/// 校验：schema/unit/items 非空/元素为对象/id 形态/仅 `kind=argv`/argv 为字符串数组。
pub fn input_set_to_plan_text(
  input_set_text : String,
  unit~ : String,
) -> String raise EngineError {
  let parsed = @json.parse(input_set_text.clamped_view()) catch {
    _ => raise error_invalid_format("input-set", "不是合法 JSON")
  }
  let root = match parsed {
    Object(map) => map
    _ => raise error_invalid_format("input-set", "根必须是对象")
  }
  let schema = match root.get("schema") {
    Some(String(text)) => text
    _ => raise error_invalid_format("input-set", "缺少 schema")
  }
  if schema != "moonbit-anything/input-set@1" {
    raise error_invalid_format("input-set", "不支持的 schema: " + schema)
  }
  let item_unit = match root.get("unit") {
    Some(String(text)) => text
    _ => raise error_invalid_format("input-set", "缺少 unit")
  }
  if unit != "" && item_unit != unit {
    raise error_invalid_format(
      "input-set",
      "unit 不一致: \{item_unit} != \{unit}",
    )
  }
  let items_json = match root.get("items") {
    Some(Array(items)) => items
    _ => raise error_invalid_format("input-set", "缺少 items 数组")
  }
  if items_json.length() == 0 {
    raise error_invalid_format("input-set", "items 不能为空")
  }
  let plan_items : Array[Json] = []
  let mut index = 1
  for raw in items_json {
    let map = match raw {
      Object(value) => value
      _ =>
        raise error_invalid_format("input-set", "items 元素必须是对象")
    }
    let id = match map.get("id") {
      Some(String(text)) => text
      _ => raise error_invalid_format("input-set", "缺少 items[].id")
    }
    if !input_set_id_valid(id) {
      raise error_invalid_format(
        "input-set",
        "items[].id 必须形如 i+≥4 位数字或 c+≥4 位数字: " + id,
      )
    }
    let kind = match map.get("kind") {
      Some(String(text)) => text
      None => "argv"
      _ => raise error_invalid_format("input-set", "kind 必须是字符串")
    }
    if kind != "argv" {
      raise error_invalid_format(
        "input-set",
        "不支持的 kind=" +
        kind +
        "（当前 record --inputs 仅支持 argv；HTTP 请用 record --http-proxy）",
      )
    }
    let argv : Array[Json] = []
    match map.get("argv") {
      Some(Array(values)) =>
        for value in values {
          match value {
            String(text) => argv.push(Json::string(text))
            _ =>
              raise error_invalid_format(
                "input-set", "argv 元素必须是字符串",
              )
          }
        }
      Some(_) => raise error_invalid_format("input-set", "argv 必须是数组")
      None => ()
    }
    let stdin_text = match map.get("stdin") {
      Some(String(text)) => text
      None => ""
      _ => raise error_invalid_format("input-set", "stdin 必须是字符串")
    }
    let item_map : Map[String, Json] = Map([])
    item_map["id"] = Json::string(input_set_plan_id(index))
    item_map["kind"] = Json::string("argv")
    item_map["argv"] = Json::array(argv)
    item_map["stdin"] = Json::string(stdin_text)
    match map.get("cwd") {
      Some(String(text)) =>
        if !text.is_empty() {
          item_map["cwd"] = Json::string(text)
        }
      Some(_) =>
        raise error_invalid_format("input-set", "cwd 必须是字符串")
      None => ()
    }
    match map.get("env") {
      Some(Object(env_map)) => {
        let env : Map[String, Json] = Map([])
        for entry in env_map {
          match entry.1 {
            String(text) => env[entry.0] = Json::string(text)
            _ =>
              raise error_invalid_format(
                "input-set", "env 值必须是字符串",
              )
          }
        }
        if env.length() > 0 {
          item_map["env"] = Json::object(env)
        }
      }
      Some(_) => raise error_invalid_format("input-set", "env 必须是对象")
      None => ()
    }
    plan_items.push(Json::object(item_map))
    index = index + 1
  }
  let out : Map[String, Json] = Map([])
  out["schema"] = Json::string("moonbit-anything/input-set@1")
  out["unit"] = Json::string(item_unit)
  out["items"] = Json::array(plan_items)
  Json::object(out).stringify()
}
