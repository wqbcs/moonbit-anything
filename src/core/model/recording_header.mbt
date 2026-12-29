///|
/// 录制头（docs/03-spec/recording-format.md §2，RF-06…RF-09）
/// 字段顺序：unit, target, nondeterministic
pub struct RecordingHeader(String, String, Array[String])

///|
pub fn RecordingHeader::unit(self : RecordingHeader) -> String {
  self.0
}

///|
pub fn RecordingHeader::target(self : RecordingHeader) -> String {
  self.1
}

///|
pub fn RecordingHeader::has_nondeterminism(
  self : RecordingHeader,
  name : String,
) -> Bool {
  for item in self.2 {
    if item == name {
      return true
    }
  }
  false
}

///|
fn require_string(
  obj : Map[String, Json],
  key : String,
) -> String raise EngineError {
  match obj.get(key) {
    Some(value) =>
      match value {
        String(text) => text
        _ =>
          raise error_invalid_format(
            "header",
            "字段 \{key} 必须是字符串",
          )
      }
    None => raise error_invalid_format("header", "缺少必填字段 \{key}")
  }
}

///|
/// MF-13 / CS-52：header 声明的非确定维度列表（解析顺序）。
pub fn RecordingHeader::nondeterministic(
  self : RecordingHeader,
) -> Array[String] {
  self.2
}

///|
/// CS-52 / RF-52：`--nondeterministic` 可声明的维度（规范顺序）。
/// W227 / CS-214 / VR-24：`unicode-normalization` 已实现（NFC；声明后比较前归一两侧字符串）。
pub fn known_nondeterminism_dimensions() -> Array[String] {
  ["time", "elapsed", "memory", "unicode-normalization"]
}

///|
/// CS-52 / RF-52：解析 `--nondeterministic <csv>`：逗号分隔、去空白、去重、规范顺序；
/// 空条目或未知维度 → Usage（2）。
pub fn parse_nondeterministic_dimensions(
  raw : String,
) -> Array[String] raise EngineError {
  let known = known_nondeterminism_dimensions()
  let picked : Array[String] = []
  for part in raw.split(",") {
    let name = part.trim().to_owned()
    if name.is_empty() {
      raise error_usage("--nondeterministic 含空条目: " + raw)
    }
    if !known.contains(name) {
      raise error_usage(
        "--nondeterministic 未知维度: " +
        name +
        "（允许: " +
        known.join(",") +
        "）",
      )
    }
    if !picked.contains(name) {
      picked.push(name)
    }
  }
  let out : Array[String] = []
  for dim in known {
    if picked.contains(dim) {
      out.push(dim)
    }
  }
  out
}

///|
/// MF-13：比较 manifest 与录制 header 的 nondeterministic 维度集合（顺序无关）。
pub fn nondeterminism_matches(
  manifest_dims : Array[String],
  header_dims : Array[String],
) -> Bool {
  for dim in manifest_dims {
    if !header_dims.contains(dim) {
      return false
    }
  }
  for dim in header_dims {
    if !manifest_dims.contains(dim) {
      return false
    }
  }
  true
}

///|
/// 校验录制首行，返回解析后的头信息。
/// RF-06 必填字段、RF-07 target 取值、RF-08 clock 缺失必须声明 time。
pub fn parse_header(line : String) -> RecordingHeader raise EngineError {
  parse_header_inner(line) catch {
    err => raise error_with_line(err, 1)
  }
}

///|
fn parse_header_inner(line : String) -> RecordingHeader raise EngineError {
  // RF-33：读取时容忍 UTF-8 BOM
  let json = @json.parse(strip_bom(line).clamped_view()) catch {
    _ => raise error_invalid_format("header", "不是合法 JSON")
  }
  let obj = match json {
    Object(map) => map
    _ => raise error_invalid_format("header", "必须是 JSON 对象")
  }
  let kind = require_string(obj, "t")
  if kind != "header" {
    raise error_invalid_format("header", "首行 t 必须是 header")
  }
  let schema = require_string(obj, "schema")
  if schema != "moonbit-anything/recording@1" {
    raise error_invalid_format(
      "schema",
      "不支持的 schema: \{schema}（请升级工具，或重新录制）",
    )
  }
  let unit = require_string(obj, "unit")
  let target = require_string(obj, "target")
  match target {
    "js" | "wasm-gc" | "native" => ()
    _ => raise error_invalid_format("target", "不支持的 target: \{target}")
  }
  match obj.get("entry") {
    Some(_) => ()
    None => raise error_invalid_format("header", "缺少必填字段 entry")
  }
  let nondeterministic : Array[String] = []
  match obj.get("nondeterministic") {
    Some(value) =>
      match value {
        Array(items) =>
          for item in items {
            match item {
              String(text) => nondeterministic.push(text)
              _ =>
                raise error_invalid_format(
                  "nondeterministic", "元素必须是字符串",
                )
            }
          }
        _ => raise error_invalid_format("nondeterministic", "必须是数组")
      }
    None => ()
  }
  let has_clock = match obj.get("pins") {
    Some(pins) =>
      match pins {
        Object(map) =>
          match map.get("clock") {
            Some(value) =>
              match value {
                String(text) => !text.trim().is_empty()
                _ => false
              }
            None => false
          }
        _ => raise error_invalid_format("pins", "pins 必须是对象")
      }
    None => false
  }
  if !has_clock && !nondeterministic.contains("time") {
    raise error_invalid_format(
      "header", "缺少 pins.clock 时必须在 nondeterministic 中声明 time",
    )
  }
  RecordingHeader(unit, target, nondeterministic)
}
