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
