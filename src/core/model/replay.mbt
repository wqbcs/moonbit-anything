///|
/// 内建回放器的一条可执行动作（ADR-0010 / DR-04…DR-12 / IP-06）。
/// 本函数解析 one-shot `call` 动作；`ctor`/`method` 与 `t=http` 由 `replay_to_observed_native`/`replay_plan_native` 在调用前分流。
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
    match ActionKind::parse(kind) {
      Some(Call) => ()
      _ =>
        raise error_invalid_format(
          "recording",
          "内建回放器此处只接受 call 动作（t=\{kind}）；stateful/HTTP 录制由 replay_to_observed_native 分流处理",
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
fn capture_expect(
  exit_code : Int32,
  stdout : Json,
  stderr : Json,
  error_code? : String,
  detail? : String,
  truncated_stream? : String,
  truncated_bytes? : Int32,
  files? : Json,
) -> Json {
  let expect : Map[String, Json] = Map([])
  expect["exit"] = Json::number(exit_code.to_double())
  expect["stdout"] = stdout
  expect["stderr"] = stderr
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
  match files {
    Some(value) => expect["files"] = value
    None => ()
  }
  Json::object(expect)
}

///|
/// 生成一行 `observed`（DR-05/DR-06/DR-10/DR-11）：保留原 input，expect 至少含 exit/stdout/stderr。
/// `stdout`/`stderr` 为 Json：文本流是字符串，二进制流是 `{"b64":"..."}`（RF-14）。
pub fn observed_call_line_json(
  call : ReplayCall,
  exit_code : Int32,
  stdout : Json,
  stderr : Json,
  error_code? : String,
  detail? : String,
  truncated_stream? : String,
  truncated_bytes? : Int32,
  files? : Json,
) -> String {
  let obj : Map[String, Json] = Map([])
  obj["t"] = Json::string("call")
  obj["id"] = Json::string(call.id())
  obj["input"] = call.input()
  obj["expect"] = capture_expect(
    exit_code,
    stdout,
    stderr,
    error_code?,
    detail?,
    truncated_stream?,
    truncated_bytes?,
    files?,
  )
  Json::object(obj).stringify()
}

///|
/// 文本便捷版：`stdout`/`stderr` 都是字符串（保持既有调用方与测试的 API）。
pub fn observed_call_line(
  call : ReplayCall,
  exit_code : Int32,
  stdout : String,
  stderr : String,
  error_code? : String,
  detail? : String,
  truncated_stream? : String,
  truncated_bytes? : Int32,
  files? : Json,
) -> String {
  observed_call_line_json(
    call,
    exit_code,
    Json::string(stdout),
    Json::string(stderr),
    error_code?,
    detail?,
    truncated_stream?,
    truncated_bytes?,
    files?,
  )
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

///|
/// 有状态协议动作（DR-20…DR-24）：`ctor` / `method`，走同一个端口的 JSON 行协议。
pub struct StatefulAction(String, String, Json)

///|
pub fn StatefulAction::id(self : StatefulAction) -> String {
  self.0
}

///|
pub fn StatefulAction::kind(self : StatefulAction) -> String {
  self.1
}

///|
pub fn StatefulAction::input(self : StatefulAction) -> Json {
  self.2
}

///|
fn replay_action_json(line : String, index : Int32) -> Json raise EngineError {
  @json.parse(line.clamped_view()) catch {
    _ =>
      raise error_invalid_format(
        "recording",
        "录制第 \{index + 1} 行不是合法 JSON",
      )
  }
}

///|
/// 录制是否包含 stateful 动作（`ctor` / `method`）；解析失败报 InvalidFormat。
pub fn recording_is_stateful(recording_text : String) -> Bool raise EngineError {
  let lines = split_text_lines(recording_text)
  if lines.length() == 0 {
    raise error_invalid_format("recording", "录制为空")
  }
  let mut index = 1
  while index < lines.length() {
    let parsed = replay_action_json(lines[index], index)
    match parsed {
      { "t": String(kind), .. } =>
        match ActionKind::parse(kind) {
          Some(Ctor) | Some(Method) => return true
          _ => ()
        }
      _ => ()
    }
    index = index + 1
  }
  false
}

///|
/// IP-31 / W174 / CS-179：录制类型枚举（`call` / `http` / `stateful`）——供 `next` 给出该类型
/// 可执行的命令模板。含 `t=http` → RecordingHttp；含 `ctor`/`method` → RecordingStateful；否则 RecordingCall。
pub fn recording_kind_enum_of(
  recording_text : String,
) -> RecordingKind raise EngineError {
  let lines = split_text_lines(recording_text)
  if lines.length() == 0 {
    raise error_invalid_format("recording", "录制为空")
  }
  let mut kind = RecordingCall
  let mut index = 1
  while index < lines.length() {
    let parsed = replay_action_json(lines[index], index)
    match parsed {
      { "t": String(action_kind), .. } =>
        match ActionKind::parse(action_kind) {
          Some(action) =>
            match RecordingKind::of_action(action) {
              RecordingHttp => return RecordingHttp
              RecordingStateful => kind = RecordingStateful
              _ => ()
            }
          None => ()
        }
      _ => ()
    }
    index = index + 1
  }
  kind
}

///|
/// IP-31 / CS-179：`recording_kind_enum_of` 的字符串形式（向后兼容：`call`/`http`/`stateful`）。
pub fn recording_kind_of(recording_text : String) -> String raise EngineError {
  recording_kind_enum_of(recording_text).to_string()
}

///|
/// 解析 stateful 回放动作；出现非 ctor/method 动作明确报错（不静默跳过）。
pub fn parse_stateful_actions(
  recording_text : String,
) -> Array[StatefulAction] raise EngineError {
  let lines = split_text_lines(recording_text)
  if lines.length() == 0 {
    raise error_invalid_format("recording", "录制为空")
  }
  let actions : Array[StatefulAction] = []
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
      Some(Ctor) | Some(Method) => ()
      _ =>
        raise error_invalid_format(
          "recording",
          "stateful 录制只允许 ctor/method 动作（遇到 t=\{kind}）",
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
    actions.push(StatefulAction(id, kind, input))
    index = index + 1
  }
  actions
}

///|
/// 生成发往端口的协议请求行（DR-20…DR-22）：ctor → op=ctor/class/args；method → op=method/handle/method/args。
pub fn stateful_request_line(action : StatefulAction) -> String {
  let input = action.input()
  let req : Map[String, Json] = Map([])
  match ActionKind::parse(action.kind()) {
    Some(Ctor) => {
      req["op"] = Json::string("ctor")
      req["class"] = Json::string(replay_string_field(input, "class"))
    }
    _ => {
      req["op"] = Json::string("method")
      req["handle"] = Json::string(replay_string_field(input, "handle"))
      req["method"] = Json::string(replay_string_field(input, "method"))
    }
  }
  let args : Array[Json] = match input {
    Object(map) =>
      match map.get("args") {
        Some(Array(items)) => items
        _ => []
      }
    _ => []
  }
  req["args"] = Json::array(args)
  Json::object(req).stringify()
}

///|
/// 生成 stateful 的 observed 行：`{t, id, input, expect}`（expect 为端口响应或错误对象）。
/// W77 / CS-82：`files` 存在且 `expect` 为对象时写入 `expect.files`（watch_files 副作用快照）。
pub fn observed_stateful_line(
  action : StatefulAction,
  expect : Json,
  files? : Json,
) -> String {
  let obj : Map[String, Json] = Map([])
  obj["t"] = Json::string(action.kind())
  obj["id"] = Json::string(action.id())
  obj["input"] = action.input()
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
/// `{"error":"<code>"}`（+可选 detail）：timeout / spawn-failed / bad-response / protocol-desync / not-executed。
pub fn stateful_error_expect(code : String, detail? : String) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["error"] = Json::string(code)
  match detail {
    Some(text) => obj["detail"] = Json::string(text)
    None => ()
  }
  Json::object(obj)
}

///|
/// `{"err":"<code>"}`：端口早退（DR-24）等协议内错误。
pub fn stateful_err_expect(code : String) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["err"] = Json::string(code)
  Json::object(obj)
}

///|
/// 解析端口响应行；非法 JSON 返回 None（DR-23 → bad-response）。
pub fn parse_response_json(line : String) -> Json? {
  let parsed = @json.parse(line.clamped_view()) catch { _ => return None }
  Some(parsed)
}

///|
/// fuzz 计划的输入项（DR-16…DR-19 / RF-32 input-set）：id、argv、stdin、cwd、env。
pub struct PlanItem(String, Array[String], String, String, Map[String, String])

///|
pub fn PlanItem::id(self : PlanItem) -> String {
  self.0
}

///|
pub fn PlanItem::argv(self : PlanItem) -> Array[String] {
  self.1
}

///|
pub fn PlanItem::stdin_text(self : PlanItem) -> String {
  self.2
}

///|
pub fn PlanItem::cwd(self : PlanItem) -> String {
  self.3
}

///|
pub fn PlanItem::env(self : PlanItem) -> Map[String, String] {
  self.4
}

///|
fn plan_id_valid(id : String) -> Bool {
  if !id.has_prefix("c") || id.length() < 5 {
    return false
  }
  let mut index = 1
  while index < id.length() {
    let unit_code = id[index]
    if unit_code < '0' || unit_code > '9' {
      return false
    }
    index = index + 1
  }
  true
}

///|
/// 解析 fuzz 计划（DR-16/DR-18）：`items[]` 的 id 必须满足 RF-10（`c` + ≥4 位数字）。
pub fn parse_plan_items(
  plan_text : String,
) -> Array[PlanItem] raise EngineError {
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
  let items : Array[PlanItem] = []
  for raw in items_json {
    match raw {
      Object(map) => {
        let id = match map.get("id") {
          Some(String(text)) => text
          _ => ""
        }
        if !plan_id_valid(id) {
          raise error_invalid_format(
            "plan",
            "计划项的 id 不满足 RF-10（c+≥4 位数字）: \{id}",
          )
        }
        let kind = match map.get("kind") {
          Some(String(text)) => text
          Some(_) => "__non_string__"
          None => "argv"
        }
        if kind != "argv" {
          raise error_invalid_format(
            "plan",
            "parse_plan_items 仅支持 argv 计划项（遇到 kind=\{kind}；HTTP 计划请走 HTTP 回放 / DR-31）",
          )
        }
        let argv : Array[String] = []
        match map.get("argv") {
          Some(Array(values)) =>
            for item in values {
              match item {
                String(text) => argv.push(text)
                _ => ()
              }
            }
          _ => ()
        }
        let stdin_text = match map.get("stdin") {
          Some(String(text)) => text
          _ => ""
        }
        let cwd_raw = match map.get("cwd") {
          Some(String(text)) => text
          _ => ""
        }
        let cwd = if cwd_raw.is_empty() { "." } else { cwd_raw }
        let env : Map[String, String] = Map([])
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
        items.push(PlanItem(id, argv, stdin_text, cwd, env))
      }
      _ => raise error_invalid_format("plan", "items 元素必须是对象")
    }
  }
  items
}

///|
/// 生成 `--plan` 模式的 observed 行（DR-16）：`input` 为 `{argv, stdin}`；
/// W65 / CS-70：计划项声明了非默认 `cwd`（≠ `.`）或非空 `env` 时同时写入，
/// 使得 `record --inputs` 产出的录制可被内建回放忠实重放。
/// `stdout`/`stderr` 为 Json（文本字符串或 `{"b64":"..."}`，RF-14）。
pub fn observed_plan_line_json(
  item : PlanItem,
  exit_code : Int32,
  stdout : Json,
  stderr : Json,
  error_code? : String,
  detail? : String,
  truncated_stream? : String,
  truncated_bytes? : Int32,
  files? : Json,
) -> String {
  let input : Map[String, Json] = Map([])
  let argv_json : Array[Json] = []
  for arg in item.argv() {
    argv_json.push(Json::string(arg))
  }
  input["argv"] = Json::array(argv_json)
  input["stdin"] = Json::string(item.stdin_text())
  if item.cwd() != "." {
    input["cwd"] = Json::string(item.cwd())
  }
  let env = item.env()
  if env.length() > 0 {
    let keys : Array[String] = []
    for entry in env {
      keys.push(entry.0)
    }
    keys.sort()
    let env_json : Map[String, Json] = Map([])
    for key in keys {
      env_json[key] = Json::string(env[key])
    }
    input["env"] = Json::object(env_json)
  }
  let obj : Map[String, Json] = Map([])
  obj["t"] = Json::string("call")
  obj["id"] = Json::string(item.id())
  obj["input"] = Json::object(input)
  obj["expect"] = capture_expect(
    exit_code,
    stdout,
    stderr,
    error_code?,
    detail?,
    truncated_stream?,
    truncated_bytes?,
    files?,
  )
  Json::object(obj).stringify()
}

///|
/// 文本便捷版：`stdout`/`stderr` 都是字符串。
pub fn observed_plan_line(
  item : PlanItem,
  exit_code : Int32,
  stdout : String,
  stderr : String,
  error_code? : String,
  detail? : String,
  truncated_stream? : String,
  truncated_bytes? : Int32,
  files? : Json,
) -> String {
  observed_plan_line_json(
    item,
    exit_code,
    Json::string(stdout),
    Json::string(stderr),
    error_code?,
    detail?,
    truncated_stream?,
    truncated_bytes?,
    files?,
  )
}

///|
/// W43 / CS-55：大小写不敏感的 .js/.mjs/.cjs 入口判定（Windows 文件系统不区分大小写）。
pub fn is_js_entry(path : String) -> Bool {
  let lower = path.to_lower()
  lower.has_suffix(".js") ||
  lower.has_suffix(".mjs") ||
  lower.has_suffix(".cjs")
}

///|
/// W130 / CS-135：`replay --json` 报告（`moonbit-anything/replay@1`）：
/// `{schema, wrote, out}`——`wrote` 为写出的 observed 动作数（不含 header），`out` 为输出路径。
pub fn replay_report_json(wrote~ : Int32, out~ : String) -> Json {
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/replay@1")
  top["wrote"] = Json::number(wrote.to_double())
  top["out"] = Json::string(out)
  Json::object(top)
}

///|
/// W148 / CS-153：成对回放受监视文件的快照基目录（去重，恒含 "."）。
/// one-shot 录制的 `call.cwd` 与 `argv` 计划项的 `cwd` 经 `roots` 还原后加入；
/// stateful/http 固定基目录 "."；解析失败不报错（真正的格式错误由回放本身抛出）。
pub fn watch_bases(
  recording_text : String,
  plan_text? : String,
  roots? : PathRoots,
) -> Array[String] {
  let bases : Array[String] = ["."]
  let r = match roots {
    Some(value) => value
    None => PathRoots::none()
  }
  let add = fn(raw : String) {
    if !raw.trim().is_empty() {
      let resolved = restore_path_placeholders(raw, r)
      if !resolved.trim().is_empty() && !bases.contains(resolved) {
        bases.push(resolved)
      }
    }
  }
  let calls = parse_replay_calls(recording_text) catch {
    _ => {
      let empty : Array[ReplayCall] = []
      empty
    }
  }
  for call in calls {
    add(call.cwd())
  }
  match plan_text {
    Some(text) => {
      let http = plan_is_http(text) catch { _ => false }
      let stateful = plan_is_stateful(text) catch { _ => false }
      if !http && !stateful {
        let items = parse_plan_items(text) catch {
          _ => {
            let empty : Array[PlanItem] = []
            empty
          }
        }
        for item in items {
          add(item.cwd())
        }
      }
    }
    None => ()
  }
  bases
}
