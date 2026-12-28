///|
/// CS-43 / IX-01…IX-07：外部输入种子（JSONL）→ 标准 `input-set@1`。
/// 种子只描述输入（argv/stdin/cwd/env），拒绝观测字段（expect/stdout/exit 等），
/// 保证"输入集只含输入不含观测"（RF-32）。工具不解析语言内测试源码（ADR-0014 不变）：
/// 外部测试运行器只需把用例输入写成种子行，转成 `input-set@1` 后交给 `record --inputs`。

///|
fn seed_item_id(index : Int32) -> String {
  let digits = index.to_string()
  let buf = StringBuilder()
  buf.write_char('i')
  let mut pad = 4 - digits.length()
  while pad > 0 {
    buf.write_char('0')
    pad = pad - 1
  }
  buf.write_string(digits)
  buf.to_string()
}

///|
fn seed_json_string_array(
  raw : Json,
  field : String,
  line_no : Int32,
) -> Array[Json] raise EngineError {
  match raw {
    Array(values) => {
      let out : Array[Json] = []
      for value in values {
        match value {
          String(text) => out.push(Json::string(text))
          _ =>
            raise error_invalid_format(
              "input-seed",
              "第 \{line_no} 行: \{field} 元素必须是字符串",
            )
        }
      }
      out
    }
    _ =>
      raise error_invalid_format(
        "input-seed",
        "第 \{line_no} 行: \{field} 必须是字符串数组",
      )
  }
}

///|
fn seed_string_object(
  raw : Json,
  field : String,
  line_no : Int32,
) -> Map[String, Json] raise EngineError {
  match raw {
    Object(entries) => {
      let out : Map[String, Json] = Map([])
      for entry in entries {
        match entry.1 {
          String(text) => out[entry.0] = Json::string(text)
          _ =>
            raise error_invalid_format(
              "input-seed",
              "第 \{line_no} 行: \{field} 值必须是字符串",
            )
        }
      }
      out
    }
    _ =>
      raise error_invalid_format(
        "input-seed",
        "第 \{line_no} 行: \{field} 必须是对象",
      )
  }
}

///|
/// W118 / CS-123：HTTP 种子形状判定（`{"kind":"http",...}`）。
fn seed_is_http(map : Map[String, Json]) -> Bool {
  match map.get("kind") {
    Some(String(text)) =>
      match InputKind::parse(text) {
        Some(InputHttp) => true
        _ => false
      }
    _ => false
  }
}

///|
/// 把种子文本转成 `input-set@1` 文本（同时返回条目数）。
/// 每行四类形状：
///  - `["arg1","arg2"]`：等价于 `argv=[...], stdin=""`；
///  - `{"argv":[...],"stdin":"...","cwd":"...","env":{...}}`：字段均可选，`argv` 缺省 `[]`；
///  - `{"op":"ctor"|"method",...}`：stateful 形状；
///  - `{"kind":"http","method":"GET","url":"...",...}`：HTTP 形状（W118 / CS-123）。
/// 未知字段一律 `InvalidFormat`（4）；空行（中间）非法；末尾空行忽略。
pub fn seed_to_input_set(
  seed_text : String,
  unit~ : String,
) -> (String, Int32) raise EngineError {
  if unit.trim().is_empty() {
    raise error_usage("inputs 需要非空的 --unit")
  }
  let cleaned = strip_bom(seed_text)
  let all_lines = cleaned.split("\n").collect().map(s => s.to_owned())
  let mut count = all_lines.length()
  while count > 0 && all_lines[count - 1].trim().is_empty() {
    count = count - 1
  }
  if count == 0 {
    raise error_invalid_format(
      "input-seed", "种子为空（至少需要 1 条输入）",
    )
  }
  let allowed_keys : Array[String] = ["argv", "stdin", "cwd", "env"]
  let items : Array[Json] = []
  let mut kind_seen : InputKind? = None
  let mut line_index = 0
  while line_index < count {
    let line_no = line_index + 1
    let raw_line = all_lines[line_index].trim().to_owned()
    if raw_line.is_empty() {
      raise error_invalid_format(
        "input-seed",
        "第 \{line_no} 行: 空行非法",
      )
    }
    let parsed = @json.parse(raw_line.clamped_view()) catch {
      _ =>
        raise error_invalid_format(
          "input-seed",
          "第 \{line_no} 行: 不是合法 JSON",
        )
    }
    let item : Map[String, Json] = Map([])
    item["id"] = Json::string(seed_item_id(items.length() + 1))
    match parsed {
      Array(_) => {
        match kind_seen {
          Some(InputStateful) | Some(InputHttp) =>
            raise error_invalid_format(
              "input-seed",
              "第 \{line_no} 行: 种子不能混用 argv/stateful 与 http 项",
            )
          _ => ()
        }
        kind_seen = Some(InputArgv)
        item["kind"] = Json::string(InputArgv.to_string())
        item["argv"] = Json::array(
          seed_json_string_array(parsed, "argv", line_no),
        )
        item["stdin"] = Json::string("")
      }
      Object(map) =>
        if seed_is_http(map) {
          match kind_seen {
            Some(InputArgv) | Some(InputStateful) =>
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: 种子不能混用 argv/stateful 与 http 项",
              )
            _ => ()
          }
          kind_seen = Some(InputHttp)
          let allowed_http : Array[String] = [
            "kind", "method", "url", "headers", "body",
          ]
          for key in map.keys() {
            if !allowed_http.contains(key) {
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: 未知字段 \{key}（http 项只允许 kind/method/url/headers/body）",
              )
            }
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
              "input-seed",
              "第 \{line_no} 行: http 项需要非空 method 与 url",
            )
          }
          item["kind"] = Json::string(InputHttp.to_string())
          item["method"] = Json::string(method_name)
          item["url"] = Json::string(url)
          match map.get("headers") {
            Some(value) => {
              let headers = seed_string_object(value, "headers", line_no)
              if headers.length() > 0 {
                item["headers"] = Json::object(headers)
              }
            }
            None => ()
          }
          match map.get("body") {
            Some(String(text)) => item["body"] = Json::string(text)
            Some(Object(body_obj)) =>
              match body_obj.get("b64") {
                Some(String(text)) => {
                  let b64 : Map[String, Json] = Map([])
                  b64["b64"] = Json::string(text)
                  item["body"] = Json::object(b64)
                }
                _ =>
                  raise error_invalid_format(
                    "input-seed",
                    "第 \{line_no} 行: http 项 body 对象只支持 {\"b64\"}",
                  )
              }
            Some(_) =>
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: http 项 body 必须是字符串或 {\"b64\"}",
              )
            None => ()
          }
        } else if map.contains("op") {
          match kind_seen {
            Some(InputArgv) | Some(InputHttp) =>
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: 种子不能混用 argv/stateful 与 http 项",
              )
            _ => ()
          }
          kind_seen = Some(InputStateful)
          let op = match map.get("op") {
            Some(String(text)) => text
            _ => ""
          }
          match ActionKind::parse(op) {
            Some(Ctor) | Some(Method) => ()
            _ =>
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: stateful 项 op 必须是 ctor 或 method",
              )
          }
          let allowed_stateful : Array[String] = if ActionKind::parse(op)
            is Some(Ctor) {
            ["op", "class", "args"]
          } else {
            ["op", "handle", "method", "args"]
          }
          for key in map.keys() {
            if !allowed_stateful.contains(key) {
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: 未知字段 \{key}（stateful 项只允许 op/class/handle/method/args）",
              )
            }
          }
          item["kind"] = Json::string(InputStateful.to_string())
          item["op"] = Json::string(op)
          if ActionKind::parse(op) is Some(Ctor) {
            let class_name = match map.get("class") {
              Some(String(text)) => text
              _ => ""
            }
            if class_name.trim().is_empty() {
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: stateful ctor 需要非空 class",
              )
            }
            item["class"] = Json::string(class_name)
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
                "input-seed",
                "第 \{line_no} 行: stateful method 需要非空 handle 与 method",
              )
            }
            item["handle"] = Json::string(handle)
            item["method"] = Json::string(method_name)
          }
          let args = match map.get("args") {
            Some(Array(values)) => values
            Some(_) =>
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: args 必须是数组",
              )
            None => []
          }
          item["args"] = Json::array(args)
        } else {
          match kind_seen {
            Some(InputStateful) | Some(InputHttp) =>
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: 种子不能混用 argv/stateful 与 http 项",
              )
            _ => ()
          }
          kind_seen = Some(InputArgv)
          item["kind"] = Json::string(InputArgv.to_string())
          for key in map.keys() {
            if !allowed_keys.contains(key) {
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: 未知字段 \{key}（种子只含输入：argv/stdin/cwd/env）",
              )
            }
          }
          let argv = match map.get("argv") {
            Some(value) => seed_json_string_array(value, "argv", line_no)
            None => []
          }
          item["argv"] = Json::array(argv)
          let stdin_text = match map.get("stdin") {
            Some(String(text)) => text
            Some(_) =>
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: stdin 必须是字符串",
              )
            None => ""
          }
          item["stdin"] = Json::string(stdin_text)
          match map.get("cwd") {
            Some(String(text)) =>
              if !text.is_empty() {
                item["cwd"] = Json::string(text)
              }
            Some(_) =>
              raise error_invalid_format(
                "input-seed",
                "第 \{line_no} 行: cwd 必须是字符串",
              )
            None => ()
          }
          match map.get("env") {
            Some(value) => {
              let env = seed_string_object(value, "env", line_no)
              if env.length() > 0 {
                item["env"] = Json::object(env)
              }
            }
            None => ()
          }
        }
      _ =>
        raise error_invalid_format(
          "input-seed",
          "第 \{line_no} 行: 每行必须是 argv 数组或对象",
        )
    }
    items.push(Json::object(item))
    line_index = line_index + 1
  }
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/input-set@1")
  root["unit"] = Json::string(unit)
  root["items"] = Json::array(items)
  (Json::object(root).stringify(), items.length())
}

///|
/// `inputs --json` 的机器可读摘要（`inputs@1`）。
pub fn inputs_report_json(
  unit~ : String,
  items~ : Int32,
  out~ : String,
) -> Json {
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/inputs@1")
  root["unit"] = Json::string(unit)
  root["items"] = Json::number(items.to_double())
  root["out"] = Json::string(out)
  Json::object(root)
}
