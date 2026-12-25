///|
/// 计划项 id（RF-10：`c` + ≥4 位十进制）：9000+ 独立号段，避免与录制冲突。
fn plan_item_id(index : Int32, variant : Int32) -> String {
  let number = 9000 + index * 10 + variant
  let mut digits = number.to_string()
  while digits.length() < 4 {
    digits = "0" + digits
  }
  "c" + digits
}

///|
/// 为一个 `call` action 生成变异输入项（docs/03-spec/recording-format.md RF-32 的 input-set 格式）
fn plan_item(
  case_id : String,
  index : Int32,
  variant : Int32,
  argv : Array[String],
  stdin : String,
) -> Json {
  let item : Map[String, Json] = Map([])
  item["id"] = Json::string(plan_item_id(index, variant))
  item["from"] = Json::string(case_id)
  item["kind"] = Json::string("argv")
  let mutated_argv : Array[Json] = []
  for arg in argv {
    mutated_argv.push(Json::string(mutate(arg, variant)))
  }
  item["argv"] = Json::array(mutated_argv)
  item["stdin"] = Json::string(mutate(stdin, variant))
  item["variant"] = Json::number(variant.to_double())
  Json::object(item)
}

///|
/// 给 URL 路径追加 `/__fuzz__`（保留查询串）——用于探测未覆盖路径/错误分支。
fn url_with_fuzz_path(url : String) -> String {
  match url.find("?") {
    Some(pos) => url[:pos].to_owned() + "/__fuzz__" + url[pos:].to_owned()
    None => url + "/__fuzz__"
  }
}

///|
/// 为一个 `http` action 生成变异计划项（RF-46 / RF-47）。
/// 确定性配方（`variant % 4`）：0 请求体加 `x`、1 删请求体末字符、2 URL 追加 `/__fuzz__`、
/// 3 方法改 `OPTIONS` 且请求体置空。`headers` 原样透传。
fn http_plan_item(
  case_id : String,
  index : Int32,
  variant : Int32,
  verb : String,
  url : String,
  headers : Json,
  body_text : String,
) -> Json {
  let item : Map[String, Json] = Map([])
  item["id"] = Json::string(plan_item_id(index, variant))
  item["from"] = Json::string(case_id)
  item["kind"] = Json::string("http")
  let mode = variant % 4
  let planned_method = if mode == 3 { "OPTIONS" } else { verb }
  let target_url = if mode == 2 { url_with_fuzz_path(url) } else { url }
  let body = if mode == 3 {
    ""
  } else if mode == 2 {
    body_text
  } else {
    mutate(body_text, variant)
  }
  item["method"] = Json::string(planned_method)
  item["url"] = Json::string(target_url)
  match headers {
    Object(map) => if map.length() > 0 { item["headers"] = Json::object(map) }
    _ => ()
  }
  item["body"] = Json::string(body)
  item["variant"] = Json::number(variant.to_double())
  Json::object(item)
}

///|
/// 生成 fuzz 计划（纯函数）：对 `call` 录制的 argv/stdin 做确定性变异，或对 `http` 录制的请求
/// （method/url/headers/body）按 RF-47 配方变异，产出 RF-32 的 input-set JSON 文本。
/// 执行侧（跑两侧程序）不在本函数内。仅支持 `call` 或 `http` 录制：stateful（`ctor`/`method`）
/// 或混合动作明确报 `InvalidFormat`（不静默产出无意义的 argv 变体）。
pub fn build_fuzz_plan(
  expected : Array[String],
  per_input~ : Int32,
) -> String raise EngineError {
  if expected.length() == 0 {
    raise error_invalid_format("recording", "录制不能为空")
  }
  if per_input <= 0 {
    raise error_usage("--per-input 必须 >= 1")
  }
  let header = parse_header(expected[0])
  let actions : Array[Json] = []
  let mut has_call = false
  let mut has_http = false
  let mut index = 1
  while index < expected.length() {
    let value = @json.parse(expected[index].clamped_view()) catch {
      _ => raise error_invalid_format("action", "不是合法 JSON")
    }
    let kind = match value {
      Object(map) =>
        match map.get("t") {
          Some(String(text)) => text
          _ => ""
        }
      _ => ""
    }
    if kind == "call" {
      has_call = true
    } else if kind == "http" {
      has_http = true
    } else {
      raise error_invalid_format(
        "fuzz",
        "fuzz 仅支持 call 或 http 录制（遇到 t=\{kind}；stateful 输入变异尚未支持）",
      )
    }
    actions.push(value)
    index = index + 1
  }
  if has_call && has_http {
    raise error_invalid_format(
      "fuzz", "fuzz 不支持混合动作录制（call + http）；请拆分为独立 unit",
    )
  }
  let items : Array[Json] = []
  let mut action_index = 1
  for value in actions {
    match value {
      Object(map) => {
        let id = match map.get("id") {
          Some(String(text)) => text
          _ => ""
        }
        if id != "" {
          let input = match map.get("input") {
            Some(Object(obj)) => obj
            _ => Map([])
          }
          if has_http {
            let verb = match input.get("method") {
              Some(String(text)) => text
              _ => ""
            }
            let url = match input.get("url") {
              Some(String(text)) => text
              _ => ""
            }
            let headers = match input.get("headers") {
              Some(headers_json) => headers_json
              None => Json::object(Map([]))
            }
            let body_text = match input.get("body") {
              Some(String(text)) => text
              _ => ""
            }
            let mut variant = 0
            while variant < per_input {
              items.push(
                http_plan_item(
                  id, action_index, variant, verb, url, headers, body_text,
                ),
              )
              variant = variant + 1
            }
          } else {
            let argv : Array[String] = []
            match input.get("argv") {
              Some(Array(values)) =>
                for item in values {
                  match item {
                    String(text) => argv.push(text)
                    _ => ()
                  }
                }
              _ => ()
            }
            let stdin = match input.get("stdin") {
              Some(String(text)) => text
              _ => ""
            }
            let mut variant = 0
            while variant < per_input {
              items.push(plan_item(id, action_index, variant, argv, stdin))
              variant = variant + 1
            }
          }
        }
      }
      _ => ()
    }
    action_index = action_index + 1
  }
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/input-set@1")
  root["unit"] = Json::string(header.unit())
  root["target"] = Json::string(header.target())
  root["items"] = Json::array(items)
  Json::object(root).stringify(indent=2)
}
