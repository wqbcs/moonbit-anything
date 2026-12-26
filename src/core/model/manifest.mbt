///|
/// unit 的索引文件（docs/03-spec/manifest-format.md MF-01…MF-18）
/// 字段顺序：unit, targets, recordings, watch_files, moon_version, port, port_target, nondeterministic, bridge_ir, updated_at, created_at, bridge_json, input_source_json
pub struct Manifest(
  String,
  Array[String],
  Map[String, String],
  Array[String],
  String,
  String?,
  String?,
  Array[String],
  String?,
  String?,
  String?,
  Json?,
  Json?,
)

///|
pub fn Manifest::new(
  unit : String,
  targets : Array[String],
  recordings : Map[String, String],
  watch_files : Array[String],
  moon_version : String,
  port? : String,
  port_target? : String,
  nondeterministic? : Array[String],
  bridge_ir? : String,
  updated_at? : String,
  created_at? : String,
  bridge? : Json,
  input_source? : Json,
) -> Manifest {
  let nondet = match nondeterministic {
    Some(value) => value
    None => []
  }
  Manifest(
    unit, targets, recordings, watch_files, moon_version, port, port_target, nondet,
    bridge_ir, updated_at, created_at, bridge, input_source,
  )
}

///|
pub fn Manifest::unit(self : Manifest) -> String {
  self.0
}

///|
pub fn Manifest::targets(self : Manifest) -> Array[String] {
  self.1
}

///|
pub fn Manifest::recording_for(self : Manifest, target : String) -> String? {
  self.2.get(target)
}

///|
pub fn Manifest::watch_files(self : Manifest) -> Array[String] {
  self.3
}

///|
pub fn Manifest::moon_version(self : Manifest) -> String {
  self.4
}

///|
/// MF-16：端口包目录（可选；gate 在该目录执行 moon build/test）。
pub fn Manifest::port(self : Manifest) -> String? {
  self.5
}

///|
/// MF-18：端口构建/测试 target（可选，`js` 或 `native`；缺省沿用 gate 的评估 target）。
pub fn Manifest::port_target(self : Manifest) -> String? {
  self.6
}

///|
/// MF-13 / CS-52：manifest 声明的非确定维度（缺省空数组）。
pub fn Manifest::nondeterministic(self : Manifest) -> Array[String] {
  self.7
}

///|
/// W48 / MF-12：`bridge.ir`（可选；相对 unit 目录的文件名）。
pub fn Manifest::bridge_ir(self : Manifest) -> String? {
  self.8
}

///|
/// W48 / MF-14：`updated_at`（可选；record 以 `--pin-clock` 写入）。
pub fn Manifest::updated_at(self : Manifest) -> String? {
  self.9
}

///|
/// W52 / MF-14：`created_at`（可选；首次 record 以 `--pin-clock` 写入，重录保留）。
pub fn Manifest::created_at(self : Manifest) -> String? {
  self.10
}

///|
/// W70 / CS-75：原始 `bridge` 对象（含 `ir`/`lang` 等字段；重录保留）。
pub fn Manifest::bridge_json(self : Manifest) -> Json? {
  self.11
}

///|
/// W71 / CS-76：原始 `input_source` 对象（含 `kind`/`spec` 等字段；重录保留）。
pub fn Manifest::input_source_json(self : Manifest) -> Json? {
  self.12
}

///|
fn manifest_string(
  obj : Map[String, Json],
  key : String,
) -> String raise EngineError {
  match obj.get(key) {
    Some(value) =>
      match value {
        String(text) => text
        _ =>
          raise error_invalid_format(
            "manifest",
            "字段 \{key} 必须是字符串",
          )
      }
    None => raise error_invalid_format("manifest", "缺少必填字段 \{key}")
  }
}

///|
fn manifest_string_array(
  obj : Map[String, Json],
  key : String,
) -> Array[String] raise EngineError {
  match obj.get(key) {
    Some(value) =>
      match value {
        Array(items) => {
          let out : Array[String] = []
          for item in items {
            match item {
              String(text) => out.push(text)
              _ =>
                raise error_invalid_format(
                  "manifest",
                  "字段 \{key} 的元素必须是字符串",
                )
            }
          }
          out
        }
        _ =>
          raise error_invalid_format(
            "manifest",
            "字段 \{key} 必须是数组",
          )
      }
    None => raise error_invalid_format("manifest", "缺少必填字段 \{key}")
  }
}

///|
fn is_known_target(target : String) -> Bool {
  target == "js" || target == "wasm-gc" || target == "native"
}

///|
/// 解析并校验 manifest（MF-05…MF-10）。`expected_unit` 用于 MF-06 的目录名一致性检查。
pub fn parse_manifest(
  text : String,
  expected_unit : String,
) -> Manifest raise EngineError {
  // RF-33：读取时容忍 UTF-8 BOM
  let json = @json.parse(strip_bom(text).clamped_view()) catch {
    _ => raise error_invalid_format("manifest", "不是合法 JSON")
  }
  let obj = match json {
    Object(map) => map
    _ => raise error_invalid_format("manifest", "根必须是对象")
  }
  let schema = manifest_string(obj, "schema")
  if schema != "moonbit-anything/manifest@1" {
    raise error_invalid_format("manifest", "不支持的 schema: \{schema}")
  }
  let unit = manifest_string(obj, "unit")
  if expected_unit != "" && unit != expected_unit {
    raise error_invalid_format(
      "manifest", "unit 与目录名不一致（MF-06）",
    )
  }
  // MF-05 / W46：entry 必填且必须是对象
  match obj.get("entry") {
    Some(Object(_)) => ()
    Some(_) =>
      raise error_invalid_format("manifest", "entry 必须是对象（MF-05）")
    None =>
      raise error_invalid_format(
        "manifest", "缺少必填字段 entry（MF-05）",
      )
  }
  let targets = manifest_string_array(obj, "targets")
  for target in targets {
    if !is_known_target(target) {
      raise error_invalid_format("targets", "不支持的后端: \{target}")
    }
  }
  let recordings : Map[String, String] = Map([])
  match obj.get("recordings") {
    Some(value) =>
      match value {
        Object(map) =>
          for entry in map {
            match entry.1 {
              String(file) => recordings[entry.0] = file
              _ =>
                raise error_invalid_format(
                  "recordings", "值必须是文件名",
                )
            }
          }
        _ => raise error_invalid_format("recordings", "必须是对象")
      }
    None =>
      raise error_invalid_format("manifest", "缺少必填字段 recordings")
  }
  // MF-07：targets 必须与 recordings 的键一致
  if targets.length() != recordings.length() {
    raise error_invalid_format(
      "manifest", "targets 与 recordings 不一致（MF-07）",
    )
  }
  for target in targets {
    if recordings.get(target) is None {
      raise error_invalid_format(
        "manifest",
        "targets 含无录制的后端: \{target}",
      )
    }
  }
  let watch_files = match obj.get("watch_files") {
    Some(value) =>
      match value {
        Array(_) => manifest_string_array(obj, "watch_files")
        _ =>
          raise error_invalid_format("manifest", "watch_files 必须是数组")
      }
    None => []
  }
  let moon_version = match obj.get("toolchain") {
    Some(value) =>
      match value {
        Object(map) => manifest_string(map, "moon")
        _ => raise error_invalid_format("manifest", "toolchain 必须是对象")
      }
    None =>
      raise error_invalid_format("manifest", "缺少必填字段 toolchain")
  }
  let port : String? = match obj.get("port") {
    Some(v) =>
      match v {
        String(text) => if text.trim().is_empty() { None } else { Some(text) }
        _ => raise error_invalid_format("manifest", "port 必须是字符串")
      }
    None => None
  }
  // MF-18：port_target 可选；空白视为未声明；仅允许 js/native（gate 支持的后端）
  let port_target : String? = match obj.get("port_target") {
    Some(v) =>
      match v {
        String(text) => {
          let trimmed = text.trim()
          if trimmed.is_empty() {
            None
          } else if trimmed == "js" || trimmed == "native" {
            Some(trimmed.to_owned())
          } else {
            raise error_invalid_format(
              "manifest",
              "port_target 必须是 js 或 native（MF-18）: \{text}",
            )
          }
        }
        _ =>
          raise error_invalid_format(
            "manifest", "port_target 必须是字符串（MF-18）",
          )
      }
    None => None
  }
  // W46 / MF-10：input_source 可选；kind ∈ {args,tests,file}；tests 必须带非空 spec
  match obj.get("input_source") {
    Some(v) =>
      match v {
        Object(imap) =>
          match imap.get("kind") {
            Some(String(kind)) =>
              if kind != "args" && kind != "tests" && kind != "file" {
                raise error_invalid_format(
                  "manifest", "input_source.kind 必须是 args/tests/file（MF-10）",
                )
              } else if kind == "tests" {
                match imap.get("spec") {
                  Some(String(spec)) if !spec.trim().is_empty() => ()
                  _ =>
                    raise error_invalid_format(
                      "manifest", "input_source.kind=tests 时必须给 spec（MF-10）",
                    )
                }
              }
            _ =>
              raise error_invalid_format(
                "manifest", "input_source.kind 必须是字符串（MF-10）",
              )
          }
        _ =>
          raise error_invalid_format(
            "manifest", "input_source 必须是对象（MF-10）",
          )
      }
    None => ()
  }
  // W71 / CS-76：保留原始 input_source 对象（kind/spec 等）供重录回写
  let input_source : Json? = match obj.get("input_source") {
    Some(Object(imap)) => Some(Json::object(imap))
    _ => None
  }
  // W46 / W48 / MF-12：bridge 可选对象；bridge.ir 若存在必须是非空字符串
  // （文件存在性由 validate_bridge_ir 在 FS 可用时检查）
  let bridge_ir : String? = match obj.get("bridge") {
    Some(v) =>
      match v {
        Object(bmap) =>
          match bmap.get("ir") {
            Some(String(ir)) if !ir.trim().is_empty() => Some(ir)
            Some(_) =>
              raise error_invalid_format(
                "manifest", "bridge.ir 必须是非空字符串（MF-12）",
              )
            None => None
          }
        _ =>
          raise error_invalid_format(
            "manifest", "bridge 必须是对象（MF-12）",
          )
      }
    None => None
  }
  // W70 / CS-75：保留原始 bridge 对象（字段与 lang）供重录回写
  let bridge : Json? = match obj.get("bridge") {
    Some(Object(bmap)) => Some(Json::object(bmap))
    _ => None
  }
  // W48 / W52 / MF-14：updated_at / created_at 可选；存在时必须是非空字符串
  let updated_at : String? = match obj.get("updated_at") {
    Some(v) =>
      match v {
        String(text) if !text.trim().is_empty() => Some(text)
        _ =>
          raise error_invalid_format(
            "manifest", "updated_at 必须是非空字符串（MF-14）",
          )
      }
    None => None
  }
  let created_at : String? = match obj.get("created_at") {
    Some(v) =>
      match v {
        String(text) if !text.trim().is_empty() => Some(text)
        _ =>
          raise error_invalid_format(
            "manifest", "created_at 必须是非空字符串（MF-14）",
          )
      }
    None => None
  }
  // MF-13：nondeterministic 可选字符串数组；缺失视为空数组，非数组/非字符串 → 4
  let nondeterministic : Array[String] = match obj.get("nondeterministic") {
    Some(value) =>
      match value {
        Array(_) => manifest_string_array(obj, "nondeterministic")
        _ =>
          raise error_invalid_format(
            "manifest", "nondeterministic 必须是数组（MF-13）",
          )
      }
    None => []
  }
  Manifest::new(
    unit,
    targets,
    recordings,
    watch_files,
    moon_version,
    port?,
    port_target?,
    nondeterministic~,
    bridge_ir?,
    updated_at?,
    created_at?,
    bridge?,
    input_source?,
  )
}

///|
/// W48 / MF-12：`bridge.ir` 必须指向真实文件（相对 unit 目录）。
/// 纯函数层不接触 FS，由 CLI / `run_unit` 在加载 manifest 时调用。
pub fn validate_bridge_ir(
  fs : FileSystem,
  unit_dir : String,
  manifest : Manifest,
) -> Unit raise EngineError {
  match manifest.bridge_ir() {
    Some(ir) => {
      let base = if unit_dir.has_suffix("/") || unit_dir.has_suffix("\\") {
        unit_dir
      } else {
        unit_dir + "/"
      }
      if !fs.exists(base + ir) {
        raise error_invalid_format(
          "manifest",
          "bridge.ir 指向的文件不存在: \{ir}（MF-12）",
        )
      }
    }
    None => ()
  }
}

///|
/// W52 / MF-12：在 manifest 文本中写入 `bridge` 字段（保留其余字段；紧凑单行输出）。
pub fn manifest_with_bridge(
  manifest_text : String,
  ir : String,
  lang : String,
) -> String raise EngineError {
  let json = @json.parse(strip_bom(manifest_text).clamped_view()) catch {
    _ => raise error_invalid_format("manifest", "不是合法 JSON")
  }
  let obj = match json {
    Object(map) => map
    _ => raise error_invalid_format("manifest", "根必须是对象")
  }
  let out : Map[String, Json] = Map([])
  for entry in obj {
    out[entry.0] = entry.1
  }
  let bridge : Map[String, Json] = Map([])
  bridge["ir"] = Json::string(ir)
  bridge["lang"] = Json::string(lang)
  out["bridge"] = Json::object(bridge)
  Json::object(out).stringify()
}

///|
/// W62 / CS-67：从 unit 目录读取 manifest 的 `watch_files`（无 manifest → `[]`）；
/// manifest 存在但不可解析/不合法 → EngineError（不静默忽略）。
pub fn manifest_watch_files(
  fs : FileSystem,
  dir : String,
  unit : String,
) -> Array[String] raise EngineError {
  let path = dir + "/" + manifest_file()
  if !fs.exists(path) {
    return []
  }
  let manifest = parse_manifest(fs.read(path), unit)
  manifest.watch_files()
}
