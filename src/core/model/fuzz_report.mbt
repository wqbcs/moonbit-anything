///|
/// CS-29：fuzz 执行结果持久化（`fuzz.json`，schema `moonbit-anything/fuzz@1`）。
/// 由 `fuzz --original <entry> --port <entry>` 写出；`coverage` / `confidence` 读取。
/// 字段顺序：schema, unit, target, cases, mismatches, status。

///|
pub fn fuzz_file() -> String {
  "fuzz.json"
}

///|
/// IP-34：目标级 fuzz 证据文件名（`fuzz.<target>.json`）。
pub fn fuzz_target_file(target : String) -> String {
  "fuzz." + target + ".json"
}

///|
/// status 由 mismatches 唯一决定：0 → "passed"；>0 → "mismatches"。
pub fn fuzz_status(mismatches : Int32) -> String {
  if mismatches == 0 {
    "passed"
  } else {
    "mismatches"
  }
}

///|
pub fn fuzz_report_value(
  unit~ : String,
  target~ : String,
  cases~ : Int32,
  mismatches~ : Int32,
) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["schema"] = Json::string("moonbit-anything/fuzz@1")
  obj["unit"] = Json::string(unit)
  obj["target"] = Json::string(target)
  obj["cases"] = Json::number(cases.to_double())
  obj["mismatches"] = Json::number(mismatches.to_double())
  obj["status"] = Json::string(fuzz_status(mismatches))
  Json::object(obj)
}

///|
pub fn fuzz_report_json(
  unit~ : String,
  target~ : String,
  cases~ : Int32,
  mismatches~ : Int32,
) -> String {
  fuzz_report_value(unit~, target~, cases~, mismatches~).stringify() + nl()
}

///|
fn fuzz_report_nonneg_int(
  map : Map[String, Json],
  key : String,
  file : String,
) -> Int32 raise EngineError {
  match map.get(key) {
    Some(Number(value, ..)) => {
      let n = value.to_int()
      if n < 0 || n.to_double() != value {
        raise error_invalid_format(file, key + " 必须是非负整数")
      }
      n
    }
    _ => raise error_invalid_format(file, "缺少数字字段 " + key)
  }
}

///|
/// 解析并校验 `fuzz.json`（CS-29）。schema/unit/字段类型/status 与 mismatches 一致性
/// 任一不满足 → `InvalidFormat`（4），不得静默当作"未跑"。
pub fn parse_fuzz_report(
  text : String,
  unit~ : String,
  file? : String,
) -> FuzzSummary raise EngineError {
  let label = match file {
    Some(name) => name
    None => "fuzz.json"
  }
  let parsed = @json.parse(strip_bom(text).clamped_view()) catch {
    _ => raise error_invalid_format(label, "不是合法 JSON")
  }
  let map = match parsed {
    Object(value) => value
    _ => raise error_invalid_format(label, "根必须是对象")
  }
  let schema = match map.get("schema") {
    Some(String(value)) => value
    _ => raise error_invalid_format(label, "缺少 schema")
  }
  if schema != "moonbit-anything/fuzz@1" {
    raise error_invalid_format(label, "不支持的 schema: " + schema)
  }
  let report_unit = match map.get("unit") {
    Some(String(value)) => value
    _ => raise error_invalid_format(label, "缺少 unit")
  }
  if unit != "" && report_unit != unit {
    raise error_invalid_format(
      label,
      "unit 不一致: \{report_unit} != \{unit}",
    )
  }
  let report_target = match map.get("target") {
    Some(String(value)) => value
    _ => raise error_invalid_format(label, "缺少 target")
  }
  let cases = fuzz_report_nonneg_int(map, "cases", label)
  let mismatches = fuzz_report_nonneg_int(map, "mismatches", label)
  let status = match map.get("status") {
    Some(String(value)) => value
    _ => raise error_invalid_format(label, "缺少 status")
  }
  if status != fuzz_status(mismatches) {
    raise error_invalid_format(
      label,
      "status=\"{status}\" 与 mismatches=\{mismatches} 不一致（CS-29）",
    )
  }
  FuzzSummary::new(true, cases, mismatches, target=report_target)
}

///|
/// 读取 unit 目录下的 fuzz 证据；缺失 → `FuzzSummary::none()`（未跑）。
/// IP-34：给定 `target` 时优先读 `fuzz.<target>.json`（文件名 target 必须与内容一致，否则
/// `InvalidFormat` 4）；目标级文件缺失才回退 legacy `fuzz.json`，且其 target 必须与评估 target
/// 一致（不同 target → 视为未跑，不跨 target 冒充）。
pub fn load_fuzz_summary(
  fs : FileSystem,
  dir : String,
  unit : String,
  target? : String,
) -> FuzzSummary raise EngineError {
  let wanted = match target {
    Some(value) => value
    None => ""
  }
  if wanted != "" {
    let scoped_path = dir + "/" + fuzz_target_file(wanted)
    if fs.exists(scoped_path) {
      let summary = parse_fuzz_report(
        fs.read(scoped_path),
        unit~,
        file=fuzz_target_file(wanted),
      )
      if summary.target() != wanted {
        raise error_invalid_format(
          fuzz_target_file(wanted),
          "fuzz.<target>.json 的 target 与文件名不一致: \{summary.target()} != \{wanted}",
        )
      }
      return summary
    }
  }
  let path = dir + "/" + fuzz_file()
  if !fs.exists(path) {
    return FuzzSummary::none()
  }
  let summary = parse_fuzz_report(fs.read(path), unit~, file=fuzz_file())
  if wanted != "" && summary.target() != wanted {
    return FuzzSummary::none()
  }
  summary
}

///|
/// IP-34：列出 unit 目录下存在的 fuzz 证据文件名（legacy `fuzz.json` 在前，
/// 其后按 `targets` 顺序的去重 `fuzz.<target>.json`）；供 record/contract 签名复用。
pub fn fuzz_evidence_files(
  fs : FileSystem,
  dir : String,
  targets : Array[String],
) -> Array[String] {
  let out : Array[String] = []
  if fs.exists(dir + "/" + fuzz_file()) {
    out.push(fuzz_file())
  }
  for target in targets {
    let name = fuzz_target_file(target)
    if !out.contains(name) && fs.exists(dir + "/" + name) {
      out.push(name)
    }
  }
  out
}
