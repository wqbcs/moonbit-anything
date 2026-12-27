///|
fn push_unique_path(paths : Array[String], path : String) -> Unit {
  if !paths.contains(path) {
    paths.push(path)
  }
}

///|
/// W75 / CS-80：`scan` 扫描的 unit 目录内产物路径（去重、保持固定顺序）。
/// 固定入口：默认录制/观测/已知差异 + 证据文件（manifest.json、fuzz.json、
/// bridge-ir.json、input-set.json）；manifest 存在时再补每个 target 的
/// `recordings[T]`、`observed.<T>.jsonl`、`fuzz.<T>.json`。
/// 不含 `contract.json`：其内容只有 sha256 十六进制指纹，纳入会触发 hex-40 误报。
pub fn scan_unit_paths(dir : String, manifest : Manifest?) -> Array[String] {
  let paths : Array[String] = []
  for
    name in [
      "recording.jsonl",
      "observed.jsonl",
      "known-diffs.jsonl",
      manifest_file(),
      fuzz_file(),
      "bridge-ir.json",
      "input-set.json",
    ] {
    push_unique_path(paths, dir + "/" + name)
  }
  match manifest {
    Some(m) =>
      for t in m.targets() {
        match m.recording_for(t) {
          Some(name) => push_unique_path(paths, dir + "/" + name)
          None => ()
        }
        push_unique_path(paths, dir + "/observed." + t + ".jsonl")
        push_unique_path(paths, dir + "/" + fuzz_target_file(t))
      }
    None => ()
  }
  paths
}

///|
/// W86 / CS-91：`scan` 的一条命中（路径、规则、样本）。
pub struct ScanFinding(String, String, String)

///|
pub fn ScanFinding::new(
  path : String,
  rule : String,
  sample : String,
) -> ScanFinding {
  ScanFinding(path, rule, sample)
}

///|
pub fn ScanFinding::path(self : ScanFinding) -> String {
  self.0
}

///|
pub fn ScanFinding::rule(self : ScanFinding) -> String {
  self.1
}

///|
pub fn ScanFinding::sample(self : ScanFinding) -> String {
  self.2
}

///|
/// W86 / CS-91：`scan --json` 报告（`moonbit-anything/scan@1`）：
/// `{schema, unit, total, ok, findings:[{path,rule,sample}]}`；`ok = total == 0`。
pub fn scan_report_json(unit~ : String, findings~ : Array[ScanFinding]) -> Json {
  let items : Array[Json] = []
  for finding in findings {
    let item : Map[String, Json] = Map([])
    item["path"] = Json::string(finding.path())
    item["rule"] = Json::string(finding.rule())
    item["sample"] = Json::string(finding.sample())
    items.push(Json::object(item))
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/scan@1")
  top["unit"] = Json::string(unit)
  top["total"] = Json::number(findings.length().to_double())
  top["ok"] = Json::boolean(findings.length() == 0)
  top["findings"] = Json::array(items)
  Json::object(top)
}
