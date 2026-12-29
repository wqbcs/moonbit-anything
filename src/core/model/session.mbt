///|
/// W193 / RF-54 / RF-55 / ADR-0020：整应用会话清单 `moonbit-anything/session@1`
/// 的纯函数解析/校验，以及动作行可选 `entry` 字段的归属校验（回放编排尚未接线，`app *` 仍保留）。

///|
/// 会话入口：字段顺序 name, kind, path。
pub struct SessionEntry(String, String, String)

///|
pub fn SessionEntry::name(self : SessionEntry) -> String {
  self.0
}

///|
pub fn SessionEntry::kind(self : SessionEntry) -> String {
  self.1
}

///|
pub fn SessionEntry::path(self : SessionEntry) -> String {
  self.2
}

///|
/// 会话清单：字段顺序 unit, target, entries, watch_files, clock。
pub struct SessionManifest(
  String,
  String,
  Array[SessionEntry],
  Array[String],
  String,
)

///|
pub fn SessionManifest::unit(self : SessionManifest) -> String {
  self.0
}

///|
pub fn SessionManifest::target(self : SessionManifest) -> String {
  self.1
}

///|
pub fn SessionManifest::entries(self : SessionManifest) -> Array[SessionEntry] {
  self.2
}

///|
pub fn SessionManifest::watch_files(self : SessionManifest) -> Array[String] {
  self.3
}

///|
pub fn SessionManifest::clock(self : SessionManifest) -> String {
  self.4
}

///|
fn session_string(
  obj : Map[String, Json],
  key : String,
) -> String raise EngineError {
  match obj.get(key) {
    Some(String(text)) if !text.trim().is_empty() => text
    Some(_) =>
      raise error_invalid_format(
        "session",
        "字段 \{key} 必须是非空字符串",
      )
    None => raise error_invalid_format("session", "缺少必填字段 \{key}")
  }
}

///|
/// 解析并校验 `session@1`（RF-54）：
/// - `schema` 必须为 `moonbit-anything/session@1`；
/// - `unit` 与 `expected_unit` 一致（非空时）；`target` ∈ {`js`,`native`}；
/// - `entries` 非空；每项 `name` 非空且唯一、`kind` ∈ {`exec`,`node`,`moonbit`}、`path` 非空；
/// - `watch_files` 可选字符串数组；`clock` 必填非空字符串；未知字段忽略（RF-25）。
pub fn parse_session_manifest(
  text : String,
  expected_unit : String,
) -> SessionManifest raise EngineError {
  let json = @json.parse(strip_bom(text).clamped_view()) catch {
    _ => raise error_invalid_format("session", "不是合法 JSON")
  }
  let obj = match json {
    Object(map) => map
    _ => raise error_invalid_format("session", "根必须是对象")
  }
  let schema = session_string(obj, "schema")
  if schema != "moonbit-anything/session@1" {
    raise error_invalid_format("session", "不支持的 schema: \{schema}")
  }
  let unit = session_string(obj, "unit")
  if expected_unit != "" && unit != expected_unit {
    raise error_invalid_format("session", "unit 与期望不一致（RF-54）")
  }
  let target = session_string(obj, "target")
  match target {
    "js" | "native" => ()
    _ => raise error_invalid_format("session", "不支持的 target: \{target}")
  }
  let entries : Array[SessionEntry] = []
  match obj.get("entries") {
    Some(Array(items)) =>
      for item in items {
        match item {
          Object(entry) => {
            let name = session_string(entry, "name")
            for existing in entries {
              if existing.name() == name {
                raise error_invalid_format(
                  "session",
                  "entries.name 重复（RF-54）: \{name}",
                )
              }
            }
            let kind = session_string(entry, "kind")
            match kind {
              "exec" | "node" | "moonbit" => ()
              _ =>
                raise error_invalid_format(
                  "session",
                  "不支持的 entry.kind: \{kind}",
                )
            }
            let path = session_string(entry, "path")
            entries.push(SessionEntry(name, kind, path))
          }
          _ =>
            raise error_invalid_format(
              "session", "entries 元素必须是对象",
            )
        }
      }
    Some(_) => raise error_invalid_format("session", "entries 必须是数组")
    None => raise error_invalid_format("session", "缺少必填字段 entries")
  }
  if entries.length() == 0 {
    raise error_invalid_format("session", "entries 不能为空（RF-54）")
  }
  let watch_files : Array[String] = []
  match obj.get("watch_files") {
    Some(Array(items)) =>
      for item in items {
        match item {
          String(text) => watch_files.push(text)
          _ =>
            raise error_invalid_format(
              "session", "watch_files 元素必须是字符串",
            )
        }
      }
    Some(_) =>
      raise error_invalid_format("session", "watch_files 必须是数组")
    None => ()
  }
  let clock = session_string(obj, "clock")
  SessionManifest(unit, target, entries, watch_files, clock)
}

///|
/// 动作行可选 `entry` 字段校验（RF-55）：缺省（`None`）等价单入口会话，返回 `""`；
/// 给出时必须出现在会话 `entries[].name` 中，否则 `InvalidFormat` 4。
pub fn validate_session_action_entry(
  entry : String?,
  manifest : SessionManifest,
) -> String raise EngineError {
  match entry {
    None => ""
    Some(name) => {
      for item in manifest.entries() {
        if item.name() == name {
          return name
        }
      }
      raise error_invalid_format(
        "action",
        "entry 未在 session entries 中声明（RF-55）: \{name}",
      )
    }
  }
}

///|
/// W195 / RF-55 / DR-33：按会话入口路由动作行。
/// - 动作行可选 `entry`：给出时必须出现在 `entries[].name`；
/// - 缺省 `entry` 仅允许单入口会话（归该入口）；多入口会话缺省 → `InvalidFormat` 4；
/// - `expected[0]` 视为 header 跳过；返回按 `entries` 顺序排列的 `(入口名, 动作行列表)`；
/// - 动作行非 JSON / 非对象 / `entry` 非字符串 → `InvalidFormat` 4。
pub fn session_route_actions(
  expected : Array[String],
  manifest : SessionManifest,
) -> Array[(String, Array[String])] raise EngineError {
  let entries = manifest.entries()
  let buckets : Array[Array[String]] = []
  let names = session_entry_names(manifest)
  let mut bucket_index = 0
  while bucket_index < entries.length() {
    buckets.push([])
    bucket_index = bucket_index + 1
  }
  let mut index = 1
  while index < expected.length() {
    let line = expected[index]
    let value = @json.parse(line.clamped_view()) catch {
      _ => raise error_invalid_format("action", "不是合法 JSON")
    }
    match value {
      Object(fields) => {
        let entry_name : String = match fields.get("entry") {
          Some(String(name)) =>
            validate_session_action_entry(Some(name), manifest)
          Some(_) =>
            raise error_invalid_format(
              "action", "entry 字段必须是字符串（RF-55）",
            )
          None =>
            if entries.length() == 1 {
              entries[0].name()
            } else {
              raise error_invalid_format(
                "action", "多入口会话的动作必须声明 entry（RF-55/DR-33）",
              )
            }
        }
        let mut slot = -1
        let mut i = 0
        while i < names.length() {
          if names[i] == entry_name {
            slot = i
          }
          i = i + 1
        }
        if slot >= 0 {
          buckets[slot].push(line)
        }
      }
      _ =>
        raise error_invalid_format(
          "action", "动作行必须是 JSON 对象（RF-55）",
        )
    }
    index = index + 1
  }
  let out : Array[(String, Array[String])] = []
  let mut i = 0
  while i < names.length() {
    out.push((names[i], buckets[i]))
    i = i + 1
  }
  out
}

///|
/// W196 / RF-54 / RF-55 / DR-34：校验会话录制文本。
/// header 必须可解析（`parse_header`）且 `unit`/`target` 与 session 一致；
/// 动作按入口路由（`session_route_actions`）；返回每个入口的动作数（按 `entries` 顺序）。
/// 空录制 / header 不符合 / 路由失败 → `InvalidFormat` 4。
pub fn session_validate_recording(
  text : String,
  manifest : SessionManifest,
) -> Array[(String, Int32)] raise EngineError {
  let lines = split_text_lines(text)
  if lines.length() == 0 {
    raise error_invalid_format("recording", "录制不能为空")
  }
  let header = parse_header(lines[0])
  if header.unit() != manifest.unit() {
    raise error_invalid_format(
      "recording", "录制 header unit 与 session unit 不一致（RF-54）",
    )
  }
  if header.target() != manifest.target() {
    raise error_invalid_format(
      "recording", "录制 header target 与 session target 不一致（RF-54）",
    )
  }
  let routed = session_route_actions(lines, manifest)
  let out : Array[(String, Int32)] = []
  for pair in routed {
    out.push((pair.0, pair.1.length()))
  }
  out
}

///|
/// W197 / RF-55：取一条动作行的会话入口名并校验归属。
/// 缺省 `entry` 仅允许单入口会话（返回该入口名）；多入口缺省 → 4；
/// 未知 `entry` / 非字符串 / 非对象 / 非 JSON → 4。
pub fn session_action_entry(
  line : String,
  manifest : SessionManifest,
) -> String raise EngineError {
  let value = @json.parse(line.clamped_view()) catch {
    _ => raise error_invalid_format("action", "不是合法 JSON")
  }
  match value {
    Object(fields) =>
      match fields.get("entry") {
        Some(String(name)) =>
          validate_session_action_entry(Some(name), manifest)
        Some(_) =>
          raise error_invalid_format(
            "action", "entry 字段必须是字符串（RF-55）",
          )
        None =>
          if manifest.entries().length() == 1 {
            manifest.entries()[0].name()
          } else {
            raise error_invalid_format(
              "action", "多入口会话的动作必须声明 entry（RF-55/DR-33）",
            )
          }
      }
    _ =>
      raise error_invalid_format(
        "action", "动作行必须是 JSON 对象（RF-55）",
      )
  }
}

///|
/// W198 / RF-55：为一条 observed 动作行写入/覆盖 `entry` 字段（保留其余字段，紧凑单行输出）。
/// 非 JSON 或非对象 → `InvalidFormat` 4。
pub fn session_tag_observed_line(
  line : String,
  entry : String,
) -> String raise EngineError {
  let value = @json.parse(line.clamped_view()) catch {
    _ => raise error_invalid_format("action", "不是合法 JSON")
  }
  match value {
    Object(fields) => {
      fields["entry"] = Json::string(entry)
      Json::object(fields).stringify()
    }
    _ =>
      raise error_invalid_format(
        "action", "动作行必须是 JSON 对象（RF-55）",
      )
  }
}

///|
/// W199 / RF-55 / DR-34：合并各入口的 observed 动作行为一份会话 observed 文本。
/// - `header_line` 必须可解析（`parse_header`）且 `unit`/`target` 与 session 一致；
/// - `parts` 的入口名必须属于 `entries[].name` 且不得重复；缺少某入口的动作视为空；
/// - 输出按 `entries` 顺序排列，动作行经 `session_tag_observed_line` 写入 `entry`，末尾带换行；
/// - 非法 header / 未知或重复入口 / 非对象动作行 → `InvalidFormat` 4。
pub fn session_merge_observed(
  header_line : String,
  parts : Array[(String, Array[String])],
  manifest : SessionManifest,
) -> String raise EngineError {
  let header = parse_header(header_line)
  if header.unit() != manifest.unit() {
    raise error_invalid_format(
      "recording", "录制 header unit 与 session unit 不一致（RF-54）",
    )
  }
  if header.target() != manifest.target() {
    raise error_invalid_format(
      "recording", "录制 header target 与 session target 不一致（RF-54）",
    )
  }
  let names : Array[String] = []
  for entry in manifest.entries() {
    names.push(entry.name())
  }
  let seen : Array[String] = []
  for part in parts {
    if !names.contains(part.0) {
      raise error_invalid_format(
        "action",
        "parts 含未知入口（RF-55）: " + part.0,
      )
    }
    if seen.contains(part.0) {
      raise error_invalid_format(
        "action",
        "parts 入口重复（RF-55）: " + part.0,
      )
    }
    seen.push(part.0)
  }
  let out_lines : Array[String] = [header_line]
  for entry in manifest.entries() {
    for part in parts {
      if part.0 == entry.name() {
        for line in part.1 {
          out_lines.push(session_tag_observed_line(line, entry.name()))
        }
      }
    }
  }
  out_lines.join("\n") + "\n"
}

///|
/// W200 / RF-55 / DR-33：会话回放输入计划——把会话录制拆成按 `entries` 顺序的
/// `(入口名, 入口路径, 单入口录制文本)` 列表，供未来 `app replay` 逐入口调用既有回放器。
/// - 录制先经 `session_validate_recording` 校验（header unit/target、动作 `entry` 归属）；
/// - 每个子录制文本 = 原 header 行 + 该入口的动作行（保持原顺序；无动作时仅 header 行 + 换行）；
/// - 入口路径原样返回 `entries[].path`（相对/占位符解析由调用方负责）。
pub fn session_replay_inputs(
  recording_text : String,
  manifest : SessionManifest,
) -> Array[(String, String, String)] raise EngineError {
  let _ = session_validate_recording(recording_text, manifest)
  let lines = split_text_lines(recording_text)
  let header_line = lines[0]
  let routed = session_route_actions(lines, manifest)
  let out : Array[(String, String, String)] = []
  for entry in manifest.entries() {
    let mut actions : Array[String] = []
    for pair in routed {
      if pair.0 == entry.name() {
        actions = pair.1
      }
    }
    let mut sub = header_line
    for line in actions {
      sub = sub + "\n" + line
    }
    sub = sub + "\n"
    out.push((entry.name(), entry.path(), sub))
  }
  out
}

///|
/// W201 / RF-54：会话清单固定文件名 `session.json`（位于 unit 目录内，与 `manifest.json` 同目录）。
pub fn session_file() -> String {
  "session.json"
}

///|
/// W202 / RF-54：从 unit 目录读取并校验 `session.json`（`session_file()`）。
/// 文件缺失沿 `FileSystem::read` 的 IO 错误；格式/unit 不一致 → `InvalidFormat` 4（带文件上下文）。
pub fn load_session_manifest(
  fs : FileSystem,
  dir : String,
  unit : String,
) -> SessionManifest raise EngineError {
  let path = dir + "/" + session_file()
  let text = fs.read(path)
  parse_session_manifest(text, unit) catch {
    err => raise error_with_file(err, path)
  }
}

///|
/// W203 / RF-54：按 `entries` 顺序返回会话入口名（去重由解析保证）。
pub fn session_entry_names(manifest : SessionManifest) -> Array[String] {
  let out : Array[String] = []
  for entry in manifest.entries() {
    out.push(entry.name())
  }
  out
}

///|
/// W208 / RF-54：按入口名查找会话入口（不存在返回 `None`）。
pub fn session_entry(
  manifest : SessionManifest,
  name : String,
) -> SessionEntry? {
  for entry in manifest.entries() {
    if entry.name() == name {
      return Some(entry)
    }
  }
  None
}

///|
/// W213 / CS-202 / DR-34：unit 目录存在 `session.json` 时校验会话录制与观测
/// （header unit/target 与动作 `entry` 归属）；不存在时为无操作（向后兼容单入口 unit）。
pub fn validate_session_if_present(
  fs : FileSystem,
  dir : String,
  unit : String,
  recording_text : String,
  observed_text? : String,
) -> Unit raise EngineError {
  let session_path = dir + "/" + session_file()
  if !fs.exists(session_path) {
    return
  }
  let manifest = load_session_manifest(fs, dir, unit)
  let _ = session_validate_recording(recording_text, manifest)
  match observed_text {
    Some(text) => {
      let _ = session_validate_recording(text, manifest)
    }
    None => ()
  }
}

///|
/// W223 / CS-212 / RF-54：unit 目录存在 `session.json` 时读取会话录制并返回各入口动作数
/// （按 entries 顺序）；不存在 `session.json` 返回 `None`（非会话 unit 不产生会话义务）。
pub fn load_session_entry_counts(
  fs : FileSystem,
  dir : String,
  unit : String,
) -> Array[(String, Int32)]? raise EngineError {
  let session_path = dir + "/" + session_file()
  if !fs.exists(session_path) {
    return None
  }
  let session = load_session_manifest(fs, dir, unit)
  let recording_path = dir + "/" + recording_file()
  let text = fs.read(recording_path)
  Some(session_validate_recording(text, session))
}
