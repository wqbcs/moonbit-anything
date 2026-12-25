///|
/// 生成 `report@1`（docs/01-product/cli-surface.md §5、CS-01…CS-06）
/// `counts` 顺序固定：cases, matched, diff, skipped, fallback
pub fn build_report(
  unit~ : String,
  target~ : String,
  verdict~ : Verdict,
  counts~ : Array[Int32],
  loosened~ : Array[String],
  not_proven~ : Array[String],
  skipped_reasons~ : Array[(String, String)],
  diffs~ : Array[CaseDiff],
  toolchain~ : Json,
  warnings? : Array[Json],
) -> Json {
  let count_obj : Map[String, Json] = Map([])
  count_obj["cases"] = Json::number(counts[0].to_double())
  count_obj["matched"] = Json::number(counts[1].to_double())
  count_obj["diff"] = Json::number(counts[2].to_double())
  count_obj["skipped"] = Json::number(counts[3].to_double())
  count_obj["fallback"] = Json::number(counts[4].to_double())
  let diff_items : Array[Json] = []
  for diff in diffs {
    let item : Map[String, Json] = Map([])
    item["case_id"] = Json::string(diff.case_id())
    item["kind"] = Json::string(diff.kind().to_string())
    let fields : Array[Json] = []
    for field in diff.fields() {
      let f : Map[String, Json] = Map([])
      f["path"] = Json::string(field.path())
      f["expected"] = Json::string(field.expected())
      f["actual"] = Json::string(field.actual())
      fields.push(Json::object(f))
    }
    item["fields"] = Json::array(fields)
    item["fallback"] = Json::boolean(false)
    diff_items.push(Json::object(item))
  }
  let loosened_items : Array[Json] = []
  for item in loosened {
    loosened_items.push(Json::string(item))
  }
  let not_proven_items : Array[Json] = []
  for item in not_proven {
    not_proven_items.push(Json::string(item))
  }
  let skipped_items : Array[Json] = []
  for item in skipped_reasons {
    let entry : Map[String, Json] = Map([])
    entry["case_id"] = Json::string(item.0)
    entry["reason"] = Json::string(item.1)
    skipped_items.push(Json::object(entry))
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/report@1")
  top["unit"] = Json::string(unit)
  top["target"] = Json::string(target)
  top["verdict"] = Json::string(verdict.to_string())
  top["counts"] = Json::object(count_obj)
  top["loosened"] = Json::array(loosened_items)
  top["not_proven"] = Json::array(not_proven_items)
  top["skipped_reasons"] = Json::array(skipped_items)
  top["diffs"] = Json::array(diff_items)
  top["toolchain"] = toolchain
  let warning_items : Array[Json] = match warnings {
    Some(items) => items
    None => []
  }
  top["warnings"] = Json::array(warning_items)
  Json::object(top)
}

///|
/// 人读模式首行（VR-15）：必须写清"这次没证明什么"，不得省略
pub fn human_not_proven_line(items : Array[String]) -> String {
  if items.length() == 0 {
    return "未证明：无（全部录制覆盖）"
  }
  let mut line = "未证明："
  let mut first = true
  for item in items {
    if !first {
      line = line + "；"
    }
    line = line + item
    first = false
  }
  line
}

///|
/// 从报告 JSON 里取字符串字段（投影需要 unit/target）
pub fn report_string_field(report : Json, key : String) -> String {
  match report {
    Object(map) =>
      match map.get(key) {
        Some(String(text)) => text
        _ => ""
      }
    _ => ""
  }
}

///|
/// `--max-report`（CS-19）：只截断报告中的 `diffs[]`（`counts` 不变）；
/// 发生截断时新增 `truncated { shown, total }`（只增不改，兼容 report@1）。
pub fn limit_report_diffs(report : Json, max_entries : Int32) -> Json {
  match report {
    Object(map) => {
      let out : Map[String, Json] = Map([])
      for key, value in map {
        out[key] = value
      }
      let limit = if max_entries < 0 { 0 } else { max_entries }
      match map.get("diffs") {
        Some(Array(diffs)) =>
          if diffs.length() > limit {
            let shown : Array[Json] = []
            for i in 0..<limit {
              shown.push(diffs[i])
            }
            out["diffs"] = Json::array(shown)
            let meta : Map[String, Json] = Map([])
            meta["shown"] = Json::number(limit.to_double())
            meta["total"] = Json::number(diffs.length().to_double())
            out["truncated"] = Json::object(meta)
          }
        _ => ()
      }
      Json::object(out)
    }
    other => other
  }
}

///|
/// 人读差异明细（cli-surface §2：每条差异给 case_id/kind/path/expected/actual）。
/// 受 `--max-report` 限制（CS-19）；超出时追加省略提示行。
pub fn human_diff_lines(
  cases : Array[CaseDiff],
  max_entries : Int32,
) -> Array[String] {
  let lines : Array[String] = []
  let limit = if max_entries < 0 { 0 } else { max_entries }
  let mut index = 0
  while index < cases.length() && index < limit {
    let case = cases[index]
    lines.push(
      "diff case=" + case.case_id() + " kind=" + case.kind().to_string(),
    )
    for field in case.fields() {
      lines.push(
        "  path=" +
        field.path() +
        " expected=" +
        field.expected() +
        " actual=" +
        field.actual(),
      )
    }
    index = index + 1
  }
  if cases.length() > index {
    lines.push(
      "… 已省略 " +
      (cases.length() - index).to_string() +
      " 条差异（--max-report 调整上限）",
    )
  }
  lines
}
