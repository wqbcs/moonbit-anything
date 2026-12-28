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
/// W66 / CS-71：取源动作的 `cwd`（非空字符串）；缺省/空串返回 ""（不写入计划项）。
fn plan_input_cwd(input : Map[String, Json]) -> String {
  match input.get("cwd") {
    Some(String(text)) => if text.is_empty() { "" } else { text }
    _ => ""
  }
}

///|
/// W66 / CS-71：取源动作的 `env`（仅字符串值，按 key 排序）；空/非对象 → `None`。
fn plan_input_env(input : Map[String, Json]) -> Json? {
  match input.get("env") {
    Some(Object(env_map)) => {
      let keys : Array[String] = []
      for entry in env_map {
        match entry.1 {
          String(_) => keys.push(entry.0)
          _ => ()
        }
      }
      if keys.is_empty() {
        return None
      }
      keys.sort()
      let out : Map[String, Json] = Map([])
      for key in keys {
        match env_map.get(key) {
          Some(String(text)) => out[key] = Json::string(text)
          _ => ()
        }
      }
      Some(Json::object(out))
    }
    _ => None
  }
}

///|
/// 为一个 `call` action 生成变异输入项（docs/03-spec/recording-format.md RF-32 的 input-set 格式）
fn plan_item(
  case_id : String,
  index : Int32,
  variant : Int32,
  argv : Array[String],
  stdin : String,
  cwd : String,
  env : Json?,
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
  if !cwd.is_empty() {
    item["cwd"] = Json::string(cwd)
  }
  match env {
    Some(value) => item["env"] = value
    None => ()
  }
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
/// W100 / CS-105：给 URL 追加查询参数 `__fuzz__=1`（已有 `?` 用 `&`，保留原查询串）。
fn url_with_fuzz_query(url : String) -> String {
  match url.find("?") {
    Some(_) => url + "&__fuzz__=1"
    None => url + "?__fuzz__=1"
  }
}

///|
/// 为一个 `http` action 生成变异计划项（RF-46 / RF-47）。
/// 确定性配方（`variant % 6`，W100 / CS-105）：0 请求体加 `x`、1 删请求体末字符、
/// 2 URL 路径追加 `/__fuzz__`、3 方法改 `OPTIONS` 且请求体置空、
/// 4 URL 追加查询参数 `__fuzz__=1`（方法/请求体不变）、5 请求体替换为 `__fuzz__`。
/// `headers` 原样透传。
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
  let mode = variant % 6
  let planned_method = if mode == 3 { "OPTIONS" } else { verb }
  let target_url = if mode == 2 {
    url_with_fuzz_path(url)
  } else if mode == 4 {
    url_with_fuzz_query(url)
  } else {
    url
  }
  let body = if mode == 3 {
    ""
  } else if mode == 2 || mode == 4 {
    body_text
  } else if mode == 5 {
    "__fuzz__"
  } else {
    mutate(body_text, mode)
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
/// 读取 stateful 输入的 `args` 数组（缺省/非数组 → 空数组）；返回副本（不共享录制里的数组）。
fn stateful_plan_args(input : Json) -> Array[Json] {
  let out : Array[Json] = []
  match input {
    Object(map) =>
      match map.get("args") {
        Some(Array(items)) =>
          for item in items {
            out.push(item)
          }
        _ => ()
      }
    _ => ()
  }
  out
}

///|
fn stateful_plan_field(input : Json, key : String) -> String {
  match input {
    Object(map) =>
      match map.get(key) {
        Some(String(text)) => text
        _ => ""
      }
    _ => ""
  }
}

///|
/// 最后参数变异：为空则 `["x"]`；末项为字符串则末尾加 `x`，否则替换为 `"x"`。
fn mutate_stateful_args_append_x(args : Array[Json]) -> Array[Json] {
  let out : Array[Json] = []
  let n = args.length()
  if n == 0 {
    out.push(Json::string("x"))
    return out
  }
  let mut i = 0
  while i < n {
    if i + 1 == n {
      match args[i] {
        String(text) => out.push(Json::string(text + "x"))
        _ => out.push(Json::string("x"))
      }
    } else {
      out.push(args[i])
    }
    i = i + 1
  }
  out
}

///|
/// 删最后参数：空 args → `[""]`。
fn mutate_stateful_args_drop_last(args : Array[Json]) -> Array[Json] {
  let out : Array[Json] = []
  let n = args.length()
  if n == 0 {
    out.push(Json::string(""))
    return out
  }
  let mut i = 0
  while i < n - 1 {
    out.push(args[i])
    i = i + 1
  }
  out
}

///|
/// 追加一个空字符串参数。
fn mutate_stateful_args_append_empty(args : Array[Json]) -> Array[Json] {
  let out : Array[Json] = []
  for item in args {
    out.push(item)
  }
  out.push(Json::string(""))
  out
}

///|
/// W99 / CS-104：末尾追加一个空对象参数 `{}`。
fn mutate_stateful_args_append_object(args : Array[Json]) -> Array[Json] {
  let out : Array[Json] = []
  for item in args {
    out.push(item)
  }
  out.push(Json::object(Map([])))
  out
}

///|
/// 为一个 `ctor`/`method` action 生成变异计划项（RF-48 / RF-49）。
/// 配方（`variant % 6`，W99 / CS-104）：
///  0 `identity-broken`：ctor → `class + "__fuzz__"`；method → `method + "__fuzz__"`（未知类/方法）
///  1 `last-arg-x`：最后参数加 `x`（空 args → `["x"]`）；2 `drop-last-arg`（空 args → `[""]`）
///  3 method → `handle + "__fuzz__"`（未知 handle）；ctor → `args` 追加 `""`
///  4 `clear-args`：`args` 置空 `[]`；5 `append-object`：`args` 末尾追加 `{}`
fn stateful_plan_item(
  case_id : String,
  index : Int32,
  variant : Int32,
  op : String,
  input : Json,
) -> Json {
  let mode = variant % 6
  let args = stateful_plan_args(input)
  let item : Map[String, Json] = Map([])
  item["id"] = Json::string(plan_item_id(index, variant))
  item["from"] = Json::string(case_id)
  item["kind"] = Json::string("stateful")
  item["op"] = Json::string(op)
  if ActionKind::parse(op) is Some(Ctor) {
    let class_name = stateful_plan_field(input, "class")
    let planned_class = if mode == 0 {
      class_name + "__fuzz__"
    } else {
      class_name
    }
    item["class"] = Json::string(planned_class)
    let planned_args = if mode == 1 {
      mutate_stateful_args_append_x(args)
    } else if mode == 2 {
      mutate_stateful_args_drop_last(args)
    } else if mode == 3 {
      mutate_stateful_args_append_empty(args)
    } else if mode == 4 {
      []
    } else if mode == 5 {
      mutate_stateful_args_append_object(args)
    } else {
      args
    }
    item["args"] = Json::array(planned_args)
  } else {
    let handle = stateful_plan_field(input, "handle")
    let method_name = stateful_plan_field(input, "method")
    let planned_handle = if mode == 3 { handle + "__fuzz__" } else { handle }
    let planned_method = if mode == 0 {
      method_name + "__fuzz__"
    } else {
      method_name
    }
    item["handle"] = Json::string(planned_handle)
    item["method"] = Json::string(planned_method)
    let planned_args = if mode == 1 {
      mutate_stateful_args_append_x(args)
    } else if mode == 2 {
      mutate_stateful_args_drop_last(args)
    } else if mode == 4 {
      []
    } else if mode == 5 {
      mutate_stateful_args_append_object(args)
    } else {
      args
    }
    item["args"] = Json::array(planned_args)
  }
  item["variant"] = Json::number(variant.to_double())
  Json::object(item)
}

///|
/// 生成 fuzz 计划（纯函数）：对 `call` 录制的 argv/stdin 做确定性变异，对 `http` 录制的请求
/// （method/url/headers/body）按 RF-47 配方变异，或对 `ctor`/`method`（stateful）录制按 RF-49
/// 配方变异，产出 RF-32 的 input-set JSON 文本。
/// 执行侧（跑两侧程序）不在本函数内。同一录制只能属于 call / http / stateful 一类；
/// 混合动作或未知 `t` 明确报 `InvalidFormat`（不静默产出无意义的变体）。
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
  let mut has_stateful = false
  let mut index = 1
  while index < expected.length() {
    let value = @json.parse(expected[index].clamped_view()) catch {
      _ =>
        raise error_invalid_format(
          "action",
          "第 \{index + 1} 行: 不是合法 JSON",
        )
    }
    let kind = match value {
      Object(map) =>
        match map.get("t") {
          Some(String(text)) => text
          _ => ""
        }
      _ => ""
    }
    match ActionKind::parse(kind) {
      Some(Call) => has_call = true
      Some(Http) => has_http = true
      Some(Ctor) | Some(Method) => has_stateful = true
      None =>
        raise error_invalid_format(
          "fuzz",
          "第 \{index + 1} 行: fuzz 仅支持 call、http 或 stateful（ctor/method）录制（遇到 t=\{kind}）",
        )
    }
    actions.push(value)
    index = index + 1
  }
  let categories = (if has_call { 1 } else { 0 }) +
    (if has_http { 1 } else { 0 }) +
    (if has_stateful { 1 } else { 0 })
  if categories > 1 {
    raise error_invalid_format(
      "fuzz", "fuzz 不支持混合动作录制（call/http/stateful）；请拆分为独立 unit",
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
          let action_kind = match map.get("t") {
            Some(String(text)) => text
            _ => ""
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
          } else if has_stateful {
            let mut variant = 0
            while variant < per_input {
              items.push(
                stateful_plan_item(
                  id,
                  action_index,
                  variant,
                  action_kind,
                  Json::object(input),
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
            let item_cwd = plan_input_cwd(input)
            let item_env = plan_input_env(input)
            let mut variant = 0
            while variant < per_input {
              items.push(
                plan_item(
                  id, action_index, variant, argv, stdin, item_cwd, item_env,
                ),
              )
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
