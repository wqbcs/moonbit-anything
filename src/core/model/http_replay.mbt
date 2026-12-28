///|
/// CS-33 / DR-26…DR-30：HTTP 录制（`t=http`）回放的纯函数层（IP-20）。
/// 输入 URL 重写、body 形态镜像、observed 行渲染都在这里；harness 只负责进程与网络。

///|
/// 一条 HTTP 回放动作：`id`、`input`（method/url/headers/body）、录制的 `expect.body` 形态、
/// 来源录制动作 id（计划项 `from`，录制解析为空串）。
pub struct HttpReplayAction(String, Json, Json, String)

///|
pub fn HttpReplayAction::id(self : HttpReplayAction) -> String {
  self.0
}

///|
fn http_replay_input_string(input : Json, key : String) -> String {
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
/// 来源录制动作 id（计划项 `from`；录制直读为空串）。
pub fn HttpReplayAction::from_id(self : HttpReplayAction) -> String {
  self.3
}

///|
/// W127 / CS-132：动作的请求 `input`（method/url/headers/body）——计划回放 observed 行保留 input。
pub fn HttpReplayAction::input_json(self : HttpReplayAction) -> Json {
  self.1
}

///|
pub fn HttpReplayAction::request_method(self : HttpReplayAction) -> String {
  http_replay_input_string(self.1, "method")
}

///|
pub fn HttpReplayAction::request_url(self : HttpReplayAction) -> String {
  http_replay_input_string(self.1, "url")
}

///|
/// 录制的 `expect.body`（用于镜像 observed body 的形态）。
pub fn HttpReplayAction::expected_body(self : HttpReplayAction) -> Json {
  self.2
}

///|
pub fn HttpReplayAction::request_headers(
  self : HttpReplayAction,
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  match self.1 {
    Object(map) =>
      match map.get("headers") {
        Some(Object(headers)) =>
          for entry in headers {
            match entry.1 {
              String(text) => out.push((entry.0, text))
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  out
}

///|
/// 请求 body 的原始字节：字符串（UTF-8）/ `{"b64": ...}` / 缺省空。
pub fn HttpReplayAction::request_body_bytes(
  self : HttpReplayAction,
) -> Bytes raise EngineError {
  let body = match self.1 {
    Object(map) => map.get("body")
    _ => None
  }
  match body {
    None | Some(Null) => @utf8.encode("")
    Some(String(text)) => @utf8.encode(text)
    Some(Object(map)) =>
      match map.get("b64") {
        Some(String(text)) =>
          @base64.decode(text) catch {
            _ =>
              raise error_invalid_format(
                "http-replay", "input.body.b64 不是合法 base64",
              )
          }
        _ =>
          raise error_invalid_format(
            "http-replay", "input.body 不支持的对象形态",
          )
      }
    Some(_) =>
      raise error_invalid_format(
        "http-replay", "input.body 必须是字符串或 {\"b64\"}",
      )
  }
}

///|
/// RF-18：录制中的 `expect.body` 为哈希形态（未开 `--save-cases`）时，回放侧也按哈希形态产出。
fn http_expected_body_hashed(expected_body : Json) -> Bool {
  match expected_body {
    Object(map) =>
      match map.get("sha256") {
        Some(String(_)) => true
        _ => false
      }
    _ => false
  }
}

///|
fn http_body_b64_json(bytes : Bytes) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["b64"] = Json::string(@base64.encode(bytes))
  Json::object(obj)
}

///|
/// DR-29：按录制 `expect.body` 的形态产出 observed body（哈希 / UTF-8 明文 / 非 UTF-8 → b64）。
pub fn http_replay_body_json(expected_body : Json, bytes : Bytes) -> Json {
  if http_expected_body_hashed(expected_body) {
    let obj : Map[String, Json] = Map([])
    obj["sha256"] = Json::string(sha256_hex_bytes(bytes))
    obj["bytes"] = Json::number(bytes.length().to_double())
    return Json::object(obj)
  }
  let text = @utf8.decode(bytes) catch { _ => return http_body_b64_json(bytes) }
  Json::string(text)
}

///|
/// DR-28/DR-29：由端口响应构造 observed 的 `expect`（响应头按 RF-42 归一：小写、排序、丢 hop-by-hop）。
pub fn HttpReplayAction::observed_expect(
  self : HttpReplayAction,
  status : Int32,
  headers : Array[(String, String)],
  body : Bytes,
) -> Json {
  let expect : Map[String, Json] = Map([])
  expect["status"] = Json::number(status.to_double())
  let header_obj : Map[String, Json] = Map([])
  for pair in proxy_normalize_response_headers(headers) {
    header_obj[pair.0] = Json::string(pair.1)
  }
  expect["headers"] = Json::object(header_obj)
  expect["body"] = http_replay_body_json(self.2, body)
  Json::object(expect)
}

///|
/// DR-05：observed 行（`t=http`）——`id` 取录制，`expect` 为回放观测。
/// W76 / CS-81：`files` 存在且 `expect` 为对象时写入 `expect.files`（watch_files 副作用快照）。
/// W127 / CS-132：`input` 存在时写入 `input`（计划驱动的 HTTP observed 保留请求，与 DR-05 形状一致）。
pub fn observed_http_line_json(
  id : String,
  expect : Json,
  input? : Json,
  files? : Json,
) -> String {
  let obj : Map[String, Json] = Map([])
  obj["t"] = Json::string("http")
  obj["id"] = Json::string(id)
  match input {
    Some(value) => obj["input"] = value
    None => ()
  }
  obj["expect"] = match files {
    Some(value) =>
      match expect {
        Object(map) => {
          let merged : Map[String, Json] = Map([])
          for entry in map {
            merged[entry.0] = entry.1
          }
          merged["files"] = value
          Json::object(merged)
        }
        _ => expect
      }
    None => expect
  }
  Json::object(obj).stringify()
}

///|
/// 回放失败动作的 `expect`：`{"error":"<code>"}`（可带 `detail`）。
pub fn http_replay_error_expect(code : String, detail~ : String = "") -> Json {
  let obj : Map[String, Json] = Map([])
  obj["error"] = Json::string(code)
  if detail != "" {
    obj["detail"] = Json::string(detail)
  }
  Json::object(obj)
}

///|
/// DR-28：把录制里的 `http://127.0.0.1:$PORT/...`（或 `localhost`）改写到回放端口。
/// 其它 URL（非 loopback、无 `$PORT`、https）返回 None（显式报 `unreplayable-url`，不静默跳过）。
pub fn http_replay_url(url : String, port : UInt16) -> String? {
  for host in ["127.0.0.1", "localhost"] {
    let prefix = "http://" + host + ":$PORT"
    if url.has_prefix(prefix) {
      let rest : StringView = url[prefix.length():]
      if rest.length() == 0 || rest[0] == '/' || rest[0] == '?' {
        let buf = StringBuilder()
        buf.write_string("http://")
        buf.write_string(host)
        buf.write_char(':')
        buf.write_string(port.to_string())
        buf.write_string(rest.to_owned())
        return Some(buf.to_string())
      }
    }
  }
  None
}

///|
/// 录制是否包含 `t=http` 动作（解析失败报 InvalidFormat）。
pub fn recording_is_http(recording_text : String) -> Bool raise EngineError {
  let lines = split_text_lines(recording_text)
  if lines.length() == 0 {
    raise error_invalid_format("recording", "录制为空")
  }
  let mut index = 1
  while index < lines.length() {
    let parsed = replay_action_json(lines[index], index)
    match parsed {
      { "t": String(kind), .. } =>
        if ActionKind::parse(kind) is Some(Http) {
          return true
        }
      _ => ()
    }
    index = index + 1
  }
  false
}

///|
/// 解析 HTTP 回放动作：只允许 `t=http`；`id` 必须满足 RF-10；`input` 必须有非空 `method`/`url`。
pub fn parse_http_actions(
  recording_text : String,
) -> Array[HttpReplayAction] raise EngineError {
  let lines = split_text_lines(recording_text)
  if lines.length() == 0 {
    raise error_invalid_format("recording", "录制为空")
  }
  let actions : Array[HttpReplayAction] = []
  let mut index = 1
  while index < lines.length() {
    let parsed = replay_action_json(lines[index], index)
    guard parsed is { "t": String(kind), "id": String(id), .. } else {
      raise error_invalid_format(
        "recording",
        "录制第 \{index + 1} 行缺少 t 或 id",
      )
    }
    match ActionKind::parse(kind) {
      Some(Http) => ()
      _ =>
        raise error_invalid_format(
          "recording",
          "HTTP 回放只允许 http 动作（遇到 t=\{kind}）",
        )
    }
    if !is_valid_action_id(id) {
      raise error_invalid_format("action", "非法 id: \{id}")
    }
    let obj = match parsed {
      Object(map) => map
      _ =>
        raise error_invalid_format(
          "recording", "录制行必须是 JSON 对象",
        )
    }
    let input = match obj.get("input") {
      Some(value) => value
      None => Json::object(Map([]))
    }
    let expect_body = match obj.get("expect") {
      Some(Object(exp)) =>
        match exp.get("body") {
          Some(value) => value
          None => null
        }
      _ => null
    }
    match input {
      Object(map) =>
        match (map.get("method"), map.get("url")) {
          (Some(String(verb)), Some(String(url_text))) =>
            if verb.trim().is_empty() || url_text.trim().is_empty() {
              raise error_invalid_format(
                id, "http input 的 method/url 不能为空",
              )
            }
          _ =>
            raise error_invalid_format(id, "http input 缺少 method 或 url")
        }
      _ => raise error_invalid_format(id, "http input 必须是对象")
    }
    actions.push(HttpReplayAction(id, input, expect_body, ""))
    index = index + 1
  }
  actions
}

///|
/// 计划是否含 `kind=http` 项（解析失败报 InvalidFormat）。
pub fn plan_is_http(plan_text : String) -> Bool raise EngineError {
  let parsed = @json.parse(plan_text.clamped_view()) catch {
    _ => raise error_invalid_format("plan", "不是合法 JSON")
  }
  let items_json : Array[Json] = match parsed {
    Object(map) =>
      match map.get("items") {
        Some(Array(items)) => items
        _ => raise error_invalid_format("plan", "缺少 items 数组")
      }
    _ => raise error_invalid_format("plan", "根必须是对象")
  }
  for raw in items_json {
    match raw {
      Object(map) =>
        match map.get("kind") {
          Some(String(kind)) =>
            if ActionKind::parse(kind) is Some(Http) {
              return true
            }
          _ => ()
        }
      _ => ()
    }
  }
  false
}

///|
/// 解析 HTTP 计划（DR-31 / RF-46）：每项必须 `kind=http`、id 满足 RF-10、含非空 method/url；
/// 可选 `headers`（对象）与 `body`（字符串或 `{"b64"}`）。混合或其它 kind → `InvalidFormat`。
pub fn parse_http_plan_actions(
  plan_text : String,
) -> Array[HttpReplayAction] raise EngineError {
  let parsed = @json.parse(plan_text.clamped_view()) catch {
    _ => raise error_invalid_format("plan", "不是合法 JSON")
  }
  let items_json : Array[Json] = match parsed {
    Object(map) =>
      match map.get("items") {
        Some(Array(items)) => items
        _ => raise error_invalid_format("plan", "缺少 items 数组")
      }
    _ => raise error_invalid_format("plan", "根必须是对象")
  }
  let actions : Array[HttpReplayAction] = []
  for raw in items_json {
    let obj = match raw {
      Object(map) => map
      _ => raise error_invalid_format("plan", "items 元素必须是对象")
    }
    let id = match obj.get("id") {
      Some(String(text)) => text
      _ => raise error_invalid_format("plan", "计划项缺少 id")
    }
    if !is_valid_action_id(id) {
      raise error_invalid_format(
        "plan",
        "计划项的 id 不满足 RF-10: \{id}",
      )
    }
    let kind = match obj.get("kind") {
      Some(String(text)) => text
      _ => "argv"
    }
    match ActionKind::parse(kind) {
      Some(Http) => ()
      _ =>
        raise error_invalid_format(
          "plan",
          "HTTP 计划只允许 kind=http 项（遇到 kind=\{kind}）",
        )
    }
    let input : Map[String, Json] = Map([])
    let verb = match obj.get("method") {
      Some(String(text)) => text
      _ => raise error_invalid_format(id, "http 计划项缺少 method")
    }
    let url_text = match obj.get("url") {
      Some(String(text)) => text
      _ => raise error_invalid_format(id, "http 计划项缺少 url")
    }
    if verb.trim().is_empty() || url_text.trim().is_empty() {
      raise error_invalid_format(
        id, "http 计划项的 method/url 不能为空",
      )
    }
    input["method"] = Json::string(verb)
    input["url"] = Json::string(url_text)
    match obj.get("headers") {
      Some(Object(headers)) => input["headers"] = Json::object(headers)
      Some(_) =>
        raise error_invalid_format(id, "http 计划项 headers 必须是对象")
      None => ()
    }
    match obj.get("body") {
      Some(String(text)) => input["body"] = Json::string(text)
      Some(Object(body_obj)) =>
        match body_obj.get("b64") {
          Some(String(text)) => {
            let b64 : Map[String, Json] = Map([])
            b64["b64"] = Json::string(text)
            input["body"] = Json::object(b64)
          }
          _ =>
            raise error_invalid_format(
              id, "http 计划项 body 对象只支持 {\"b64\"}",
            )
        }
      Some(_) =>
        raise error_invalid_format(
          id, "http 计划项 body 必须是字符串或 {\"b64\"}",
        )
      None => ()
    }
    let from_id = match obj.get("from") {
      Some(String(text)) => text
      _ => ""
    }
    actions.push(HttpReplayAction(id, Json::object(input), null, from_id))
  }
  actions
}

///|
/// W117 / CS-122：`record --inputs` 的 HTTP 计划观测补齐 `input`（method/url/headers/body）——
/// W127 / CS-132 起计划驱动回放已自带 `input`（`observed_http_line_json(input?)`），本函数保留为幂等合并。
pub fn merge_http_plan_inputs(
  plan_text : String,
  observed_lines : Array[String],
) -> Array[String] raise EngineError {
  let parsed_plan = @json.parse(plan_text.clamped_view()) catch {
    _ => raise error_invalid_format("plan", "不是合法 JSON")
  }
  let items = match parsed_plan {
    Object(map) =>
      match map.get("items") {
        Some(Array(values)) => values
        _ => raise error_invalid_format("plan", "缺少 items 数组")
      }
    _ => raise error_invalid_format("plan", "根必须是对象")
  }
  let _ = parse_http_plan_actions(plan_text)
  if observed_lines.length() == 0 {
    raise error_invalid_format("observed", "观测文件为空")
  }
  if observed_lines.length() - 1 != items.length() {
    raise error_invalid_format(
      "observed", "观测动作数与 HTTP 计划项数不一致",
    )
  }
  let out : Array[String] = [observed_lines[0]]
  let mut i = 0
  while i < items.length() {
    let item = match items[i] {
      Object(map) => map
      _ => raise error_invalid_format("plan", "items 元素必须是对象")
    }
    let input_map : Map[String, Json] = Map([])
    input_map["method"] = match item.get("method") {
      Some(value) => value
      None => Json::string("")
    }
    input_map["url"] = match item.get("url") {
      Some(value) => value
      None => Json::string("")
    }
    match item.get("headers") {
      Some(value) => input_map["headers"] = value
      None => ()
    }
    match item.get("body") {
      Some(value) => input_map["body"] = value
      None => ()
    }
    let parsed_obs = @json.parse(observed_lines[i + 1].clamped_view()) catch {
      _ => raise error_invalid_format("observed", "不是合法 JSON")
    }
    let obs_map = match parsed_obs {
      Object(map) => map
      _ => raise error_invalid_format("observed", "动作必须是对象")
    }
    let new_obj : Map[String, Json] = Map([])
    new_obj["t"] = match obs_map.get("t") {
      Some(value) => value
      None => Json::string("http")
    }
    new_obj["id"] = match obs_map.get("id") {
      Some(value) => value
      None => Json::string("")
    }
    new_obj["input"] = Json::object(input_map)
    match obs_map.get("expect") {
      Some(value) => new_obj["expect"] = value
      None => ()
    }
    for entry in obs_map {
      if entry.0 != "t" &&
        entry.0 != "id" &&
        entry.0 != "input" &&
        entry.0 != "expect" {
        new_obj[entry.0] = entry.1
      }
    }
    out.push(Json::object(new_obj).stringify())
    i = i + 1
  }
  out
}
