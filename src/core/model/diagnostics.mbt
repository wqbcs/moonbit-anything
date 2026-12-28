///|
/// W153 / CS-158：ER-12/ER-13 诊断包（`moonbit-anything/diagnostics@1`）。
/// 字段：`schema/unit/target/manifest/counts/toolchain/moon_version_all/platform{os,arch}/recent_cases/env`。
/// `env` 只保留白名单键（`TZ`/`LANG`/`NODE_ENV`）的存在性布尔，**不含任何值**（ER-13）；
/// `recent_cases` 最多取最后 20 条（ER-12）。
pub fn diagnostics_json(
  unit~ : String,
  target~ : String,
  manifest~ : Json?,
  counts~ : Counts,
  toolchain~ : Json,
  moon_version_all~ : String,
  os~ : String,
  arch~ : String,
  recent_cases~ : Array[(String, String)],
  env_presence~ : Array[(String, Bool)],
) -> Json {
  let counts_obj : Map[String, Json] = Map([])
  counts_obj["cases"] = Json::number(counts.cases().to_double())
  counts_obj["matched"] = Json::number(counts.matched().to_double())
  counts_obj["diff"] = Json::number(counts.diff().to_double())
  counts_obj["skipped"] = Json::number(counts.skipped().to_double())
  counts_obj["fallback"] = Json::number(counts.fallback().to_double())
  let platform : Map[String, Json] = Map([])
  platform["os"] = Json::string(os)
  platform["arch"] = Json::string(arch)
  let cases : Array[Json] = []
  let case_start = if recent_cases.length() > 20 {
    recent_cases.length() - 20
  } else {
    0
  }
  let mut i = case_start
  while i < recent_cases.length() {
    let entry : Map[String, Json] = Map([])
    entry["case_id"] = Json::string(recent_cases[i].0)
    entry["status"] = Json::string(recent_cases[i].1)
    cases.push(Json::object(entry))
    i += 1
  }
  let env_allowed : Array[String] = ["TZ", "LANG", "NODE_ENV"]
  let env_map : Map[String, Json] = Map([])
  for name in env_allowed {
    let mut present = false
    for pair in env_presence {
      if pair.0 == name && pair.1 {
        present = true
      }
    }
    env_map[name] = Json::boolean(present)
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/diagnostics@1")
  top["unit"] = Json::string(unit)
  top["target"] = Json::string(target)
  match manifest {
    Some(value) => top["manifest"] = value
    None => top["manifest"] = null
  }
  top["counts"] = Json::object(counts_obj)
  top["toolchain"] = toolchain
  top["moon_version_all"] = Json::string(moon_version_all)
  top["platform"] = Json::object(platform)
  top["recent_cases"] = Json::array(cases)
  top["env"] = Json::object(env_map)
  Json::object(top)
}

///|
/// W153 / CS-158：从 observed 文本与差异列表生成「最近 20 条 case_id + 状态」
/// （有差异的 case 状态取差异 kind，其余 `matched`；非对象/无 id 的行跳过）。
pub fn diagnostics_recent_cases(
  observed_text : String,
  diffs : Array[CaseDiff],
) -> Array[(String, String)] {
  let kinds : Map[String, String] = Map([])
  for diff in diffs {
    let id = diff.case_id()
    if kinds.get(id) is None {
      kinds[id] = diff.kind().to_string()
    }
  }
  let rows : Array[(String, String)] = []
  let lines = split_text_lines(observed_text)
  let mut index = 1
  while index < lines.length() {
    let parsed = @json.parse(lines[index].clamped_view()) catch { _ => null }
    match parsed {
      { "id": String(id), .. } => {
        let status = match kinds.get(id) {
          Some(kind) => kind
          None => "matched"
        }
        rows.push((id, status))
      }
      _ => ()
    }
    index += 1
  }
  let out : Array[(String, String)] = []
  let row_start = if rows.length() > 20 { rows.length() - 20 } else { 0 }
  let mut i = row_start
  while i < rows.length() {
    out.push(rows[i])
    i += 1
  }
  out
}

///|
/// W153 / CS-158：诊断包文件名（相对 unit 目录）。
pub fn diagnostics_file() -> String {
  "diagnostics.json"
}
