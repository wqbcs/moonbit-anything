///|
/// CS-32 / RF-32 / RF-51：输入集（`input-set@1`）到内建回放器计划的转换（W37）。
/// 输入集只含输入不含观测；`items[].id`（`iNNNN` 或 `cNNNN`）按生成顺序映射为 `c0001…`。
/// 支持全 `kind=argv` 或全 `kind=stateful`；混用或其它 kind（HTTP）明确报错，不静默跳过。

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
fn input_set_stateful_plan_text(
  items_json : Array[Json],
  item_unit : String,
) -> String raise EngineError {
  let plan_items : Array[Json] = []
  let mut index = 1
  let mut item_index = 0
  while item_index < items_json.length() {
    let map = match items_json[item_index] {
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
    let op = match map.get("op") {
      Some(String(text)) => text
      _ => ""
    }
    match ActionKind::parse(op) {
      Some(Ctor) | Some(Method) => ()
      _ =>
        raise error_invalid_format(
          "input-set",
          "stateful 项 op 必须是 ctor 或 method: " + op,
        )
    }
    let args = match map.get("args") {
      Some(Array(values)) => values
      Some(_) => raise error_invalid_format("input-set", "args 必须是数组")
      None => []
    }
    let item_map : Map[String, Json] = Map([])
    item_map["id"] = Json::string(input_set_plan_id(index))
    item_map["kind"] = Json::string(InputStateful.to_string())
    item_map["op"] = Json::string(op)
    if ActionKind::parse(op) is Some(Ctor) {
      let class_name = match map.get("class") {
        Some(String(text)) => text
        _ => ""
      }
      if class_name.trim().is_empty() {
        raise error_invalid_format(
          "input-set", "stateful ctor 需要非空 class",
        )
      }
      item_map["class"] = Json::string(class_name)
    } else {
      let handle = match map.get("handle") {
        Some(String(text)) => text
        _ => ""
      }
      let method_name = match map.get("method") {
        Some(String(text)) => text
        _ => ""
      }
      if handle.trim().is_empty() || method_name.trim().is_empty() {
        raise error_invalid_format(
          "input-set", "stateful method 需要非空 handle 与 method",
        )
      }
      item_map["handle"] = Json::string(handle)
      item_map["method"] = Json::string(method_name)
    }
    item_map["args"] = Json::array(args)
    plan_items.push(Json::object(item_map))
    index = index + 1
    item_index = item_index + 1
  }
  let out : Map[String, Json] = Map([])
  out["schema"] = Json::string("moonbit-anything/input-set@1")
  out["unit"] = Json::string(item_unit)
  out["items"] = Json::array(plan_items)
  Json::object(out).stringify()
}

///|
/// W117 / CS-122：`kind=http` 输入集项 → HTTP 计划项（`kind=http`，id 重编号 `c0001…`）。
/// 校验：`method`/`url` 非空字符串；`headers` 可选对象；`body` 可选字符串或 `{"b64"}`。
fn input_set_http_plan_text(
  items_json : Array[Json],
  item_unit : String,
) -> String raise EngineError {
  let plan_items : Array[Json] = []
  let mut index = 1
  let mut item_index = 0
  while item_index < items_json.length() {
    let map = match items_json[item_index] {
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
    let method_name = match map.get("method") {
      Some(String(text)) => text
      _ => ""
    }
    let url = match map.get("url") {
      Some(String(text)) => text
      _ => ""
    }
    if method_name.trim().is_empty() || url.trim().is_empty() {
      raise error_invalid_format(
        "input-set", "http 项需要非空 method 与 url",
      )
    }
    let item_map : Map[String, Json] = Map([])
    item_map["id"] = Json::string(input_set_plan_id(index))
    item_map["kind"] = Json::string(InputHttp.to_string())
    item_map["method"] = Json::string(method_name)
    item_map["url"] = Json::string(url)
    match map.get("headers") {
      Some(Object(headers)) => item_map["headers"] = Json::object(headers)
      Some(_) =>
        raise error_invalid_format(
          "input-set", "http 项 headers 必须是对象",
        )
      None => ()
    }
    match map.get("body") {
      Some(String(text)) => item_map["body"] = Json::string(text)
      Some(Object(body_obj)) =>
        match body_obj.get("b64") {
          Some(String(text)) => {
            let b64 : Map[String, Json] = Map([])
            b64["b64"] = Json::string(text)
            item_map["body"] = Json::object(b64)
          }
          _ =>
            raise error_invalid_format(
              "input-set", "http 项 body 对象只支持 {\"b64\"}",
            )
        }
      Some(_) =>
        raise error_invalid_format(
          "input-set", "http 项 body 必须是字符串或 {\"b64\"}",
        )
      None => ()
    }
    plan_items.push(Json::object(item_map))
    index = index + 1
    item_index = item_index + 1
  }
  let out : Map[String, Json] = Map([])
  out["schema"] = Json::string("moonbit-anything/input-set@1")
  out["unit"] = Json::string(item_unit)
  out["items"] = Json::array(plan_items)
  Json::object(out).stringify()
}

///|
/// 把 input-set 文本转为内建回放器的 plan 文本（id 重编号为 `c0001…`，按 items 顺序）。
/// 校验：schema/unit/items 非空/元素为对象/id 形态；kind 只能全为 `argv` 或全为 `stateful`
/// （混用或其它 kind → `InvalidFormat` 4）；argv 项按字符串数组校验，stateful 项按 RF-48 字段校验。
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
  let mut has_argv = false
  let mut has_stateful = false
  let mut has_http = false
  let mut probe = 0
  while probe < items_json.length() {
    let map = match items_json[probe] {
      Object(value) => value
      _ =>
        raise error_invalid_format("input-set", "items 元素必须是对象")
    }
    let kind_text = match map.get("kind") {
      Some(String(text)) => text
      None => "argv"
      _ => raise error_invalid_format("input-set", "kind 必须是字符串")
    }
    match InputKind::parse(kind_text) {
      Some(InputArgv) => has_argv = true
      Some(InputStateful) => has_stateful = true
      Some(InputHttp) => has_http = true
      None =>
        raise error_invalid_format(
          "input-set",
          "不支持的 kind=" +
          kind_text +
          "（record --inputs 支持 argv、stateful 与 http）",
        )
    }
    probe = probe + 1
  }
  let kind_count = (if has_argv { 1 } else { 0 }) +
    (if has_stateful { 1 } else { 0 }) +
    (if has_http { 1 } else { 0 })
  if kind_count > 1 {
    raise error_invalid_format(
      "input-set", "input-set 不能混用 kind（argv/stateful/http）",
    )
  }
  if has_stateful {
    return input_set_stateful_plan_text(items_json, item_unit)
  }
  if has_http {
    return input_set_http_plan_text(items_json, item_unit)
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
    item_map["kind"] = Json::string(InputArgv.to_string())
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

///|
/// W119 / CS-124：`replay --plan` 若收到 `input-set@1`（schema 匹配），先按与 `record --inputs`
/// 同一规则转为计划文本（id 重编号 `c0001…`，支持 argv/stateful/http）；否则原样返回给计划解析。
pub fn plan_text_maybe_input_set(
  plan_text : String,
) -> String raise EngineError {
  let parsed = @json.parse(plan_text.clamped_view()) catch {
    _ => return plan_text
  }
  match parsed {
    Object(map) =>
      match map.get("schema") {
        Some(String(schema)) =>
          if schema == "moonbit-anything/input-set@1" {
            input_set_to_plan_text(plan_text, unit="")
          } else {
            plan_text
          }
        _ => plan_text
      }
    _ => plan_text
  }
}
