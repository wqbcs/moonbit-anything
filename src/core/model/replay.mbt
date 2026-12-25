///|
/// 内建回放器的一条可执行动作（ADR-0010 / DR-04…DR-12 / IP-06）。
/// 目前支持 one-shot `call` 动作；`ctor`/`method` 由旧 driver 兼容层处理（后续阶段迁入）。
pub struct ReplayCall(
  String,
  Json,
  Array[String],
  String,
  String,
  Map[String, String],
)

///|
pub fn ReplayCall::id(self : ReplayCall) -> String {
  self.0
}

///|
pub fn ReplayCall::input(self : ReplayCall) -> Json {
  self.1
}

///|
pub fn ReplayCall::argv(self : ReplayCall) -> Array[String] {
  self.2
}

///|
pub fn ReplayCall::stdin_text(self : ReplayCall) -> String {
  self.3
}

///|
pub fn ReplayCall::cwd(self : ReplayCall) -> String {
  self.4
}

///|
pub fn ReplayCall::env(self : ReplayCall) -> Map[String, String] {
  self.5
}

///|
/// 录制首行（header）原样返回（DR-04：不得重新序列化）。
pub fn replay_header_line(recording_text : String) -> String raise EngineError {
  let lines = split_text_lines(recording_text)
  if lines.length() == 0 {
    raise error_invalid_format("recording", "录制为空")
  }
  lines[0]
}

///|
fn replay_string_field(input : Json, key : String) -> String {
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
/// 解析录制里的 one-shot 回放动作（DR-05/DR-09/DR-12）。
/// 遇到非 `call`（例如 stateful 的 ctor/method）明确报错，不静默跳过（DR-08）。
pub fn parse_replay_calls(
  recording_text : String,
) -> Array[ReplayCall] raise EngineError {
  let lines = split_text_lines(recording_text)
  if lines.length() == 0 {
    raise error_invalid_format("recording", "录制为空")
  }
  let calls : Array[ReplayCall] = []
  let mut index = 1
  while index < lines.length() {
    let line = lines[index]
    let parsed = @json.parse(line.clamped_view()) catch {
      _ =>
        raise error_invalid_format(
          "recording",
          "录制第 \{index + 1} 行不是合法 JSON",
        )
    }
    guard parsed is { "t": String(kind), .. } else {
      raise error_invalid_format(
        "recording",
        "录制第 \{index + 1} 行缺少 t",
      )
    }
    if kind != "call" {
      raise error_invalid_format(
        "recording",
        "内建回放器目前只支持 call 动作（t=\{kind}，stateful 仍用 driver.mjs 兼容层）",
      )
    }
    let id = match parsed {
      Object(map) =>
        match map.get("id") {
          Some(String(text)) => text
          _ => ""
        }
      _ => ""
    }
    if id == "" {
      raise error_invalid_format(
        "recording",
        "录制第 \{index + 1} 行缺少 id",
      )
    }
    let input = match parsed {
      Object(map) =>
        match map.get("input") {
          Some(value) => value
          None => Json::object(Map([]))
        }
      _ => Json::object(Map([]))
    }
    let argv : Array[String] = []
    match input {
      Object(map) =>
        match map.get("argv") {
          Some(Array(items)) =>
            for item in items {
              match item {
                String(text) => argv.push(text)
                _ => ()
              }
            }
          _ => ()
        }
      _ => ()
    }
    let env : Map[String, String] = Map([])
    match input {
      Object(map) =>
        match map.get("env") {
          Some(Object(env_map)) =>
            for entry in env_map {
              match entry.1 {
                String(text) => env[entry.0] = text
                _ => ()
              }
            }
          _ => ()
        }
      _ => ()
    }
    let stdin_text = replay_string_field(input, "stdin")
    let cwd_raw = replay_string_field(input, "cwd")
    let cwd = if cwd_raw.is_empty() { "." } else { cwd_raw }
    calls.push(ReplayCall(id, input, argv, stdin_text, cwd, env))
    index = index + 1
  }
  calls
}

///|
/// 生成一行 `observed`（DR-05/DR-06/DR-10/DR-11）：保留原 input，expect 至少含 exit/stdout/stderr。
pub fn observed_call_line(
  call : ReplayCall,
  exit_code : Int32,
  stdout : String,
  stderr : String,
  error_code? : String,
  detail? : String,
  truncated_stream? : String,
  truncated_bytes? : Int32,
) -> String {
  let expect : Map[String, Json] = Map([])
  expect["exit"] = Json::number(exit_code.to_double())
  expect["stdout"] = Json::string(stdout)
  expect["stderr"] = Json::string(stderr)
  match error_code {
    Some(code) => expect["error"] = Json::string(code)
    None => ()
  }
  match detail {
    Some(text) => expect["detail"] = Json::string(text)
    None => ()
  }
  match (truncated_stream, truncated_bytes) {
    (Some(stream), Some(total)) => {
      let info : Map[String, Json] = Map([])
      info["stream"] = Json::string(stream)
      info["bytes"] = Json::number(total.to_double())
      expect["truncated"] = Json::object(info)
    }
    _ => ()
  }
  let obj : Map[String, Json] = Map([])
  obj["t"] = Json::string("call")
  obj["id"] = Json::string(call.id())
  obj["input"] = call.input()
  obj["expect"] = Json::object(expect)
  Json::object(obj).stringify()
}

///|
/// DR-07：超过 1 MiB 的输出截断并记录原始字节数（与旧 driver 的 Buffer.subarray 行为一致）。
/// 返回 `(截断后的文本, 原始字节数)`；未超限时字节数为 0。
pub fn truncate_capture(text : String, limit_bytes : Int32) -> (String, Int32) {
  let bytes = @utf8.encode(text.clamped_view())
  if bytes.length() <= limit_bytes {
    (text, 0)
  } else {
    let head = bytes.clamped_view(end=limit_bytes)
    (@utf8.decode_lossy(head), bytes.length())
  }
}
