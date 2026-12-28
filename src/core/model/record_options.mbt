///|
/// W180 / CS-185：`record` 的可选项解析结果（重录时保留既有 manifest 字段，CLI 显式覆盖）。
/// 字段顺序：watch_files, clock, nondeterministic, port, port_target, created_at,
/// bridge_json, input_source_json。
pub struct RecordOptions(
  Array[String],
  String,
  Array[String],
  String?,
  String?,
  String?,
  Json?,
  Json?,
)

///|
pub fn RecordOptions::watch_files(self : RecordOptions) -> Array[String] {
  self.0
}

///|
pub fn RecordOptions::clock(self : RecordOptions) -> String {
  self.1
}

///|
pub fn RecordOptions::nondeterministic(self : RecordOptions) -> Array[String] {
  self.2
}

///|
pub fn RecordOptions::port(self : RecordOptions) -> String? {
  self.3
}

///|
pub fn RecordOptions::port_target(self : RecordOptions) -> String? {
  self.4
}

///|
pub fn RecordOptions::created_at(self : RecordOptions) -> String? {
  self.5
}

///|
pub fn RecordOptions::bridge_json(self : RecordOptions) -> Json? {
  self.6
}

///|
pub fn RecordOptions::input_source_json(self : RecordOptions) -> Json? {
  self.7
}

///|
/// 解析 record 可选项：
/// - `--watch-files` 显式优先，否则保留既有 manifest `watch_files`；
/// - `--pin-clock` 校验归一（缺省 `2026-01-01T00:00:00Z`）；
/// - `--nondeterministic` 显式优先，否则保留既有 manifest 声明；
/// - `port` / `port_target` / `created_at` / `bridge` / `input_source` 保留既有 manifest。
pub fn resolve_record_options(
  parsed : ParsedArgs,
  existing : Manifest?,
) -> RecordOptions raise EngineError {
  let watch_files : Array[String] = match parsed.flag("watch-files") {
    Some(raw) => parse_watch_files(raw)
    None =>
      match existing {
        Some(m) => m.watch_files()
        None => []
      }
  }
  let port = match existing {
    Some(m) => m.port()
    None => None
  }
  let port_target = match existing {
    Some(m) => m.port_target()
    None => None
  }
  let created_at = match existing {
    Some(m) => m.created_at()
    None => None
  }
  let bridge = match existing {
    Some(m) => m.bridge_json()
    None => None
  }
  let input_source = match existing {
    Some(m) => m.input_source_json()
    None => None
  }
  let clock = match parsed.flag("pin-clock") {
    Some(raw) => validate_pin_clock(raw)
    None => "2026-01-01T00:00:00Z"
  }
  let nondeterministic : Array[String] = match parsed.flag("nondeterministic") {
    Some(raw) => parse_nondeterministic_dimensions(raw)
    None =>
      match existing {
        Some(m) => m.nondeterministic()
        None => []
      }
  }
  RecordOptions(
    watch_files, clock, nondeterministic, port, port_target, created_at, bridge,
    input_source,
  )
}
