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
    // CS-12：文本流差异的首个差异位置（line/column，1-based）
    let mut loc_found : (Int32, Int32)? = None
    for field in diff.fields() {
      match loc_found {
        Some(_) => ()
        None =>
          match field_diff_loc(field) {
            Some(pair) => loc_found = Some(pair)
            None => ()
          }
      }
    }
    match loc_found {
      Some(pair) => {
        let loc_obj : Map[String, Json] = Map([])
        loc_obj["line"] = Json::number(pair.0.to_double())
        loc_obj["column"] = Json::number(pair.1.to_double())
        item["loc"] = Json::object(loc_obj)
      }
      None => ()
    }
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
      let loc_suffix = match field_diff_loc(field) {
        Some(pair) => " loc=" + pair.0.to_string() + ":" + pair.1.to_string()
        None => ""
      }
      lines.push(
        "  path=" +
        field.path() +
        " expected=" +
        field.expected() +
        " actual=" +
        field.actual() +
        loc_suffix,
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

///|
/// CS-12：首个差异位置（1-based line / column；column 按 UTF-16 code unit 计）。
/// 相同 → None；一方是另一方前缀 → 较短者末尾位置。
pub fn first_diff_location(
  expected : String,
  actual : String,
) -> (Int32, Int32)? {
  let mut line = 1
  let mut column = 1
  let mut index = 0
  let n = if expected.length() < actual.length() {
    expected.length()
  } else {
    actual.length()
  }
  while index < n {
    let left = expected[index]
    let right = actual[index]
    if left != right {
      return Some((line, column))
    }
    if left == '\n' {
      line = line + 1
      column = 1
    } else {
      column = column + 1
    }
    index = index + 1
  }
  if expected.length() == actual.length() {
    None
  } else {
    Some((line, column))
  }
}

///|
/// 把字段里的 JSON 字符串字面量解码回原文；非字符串/哨兵占位返回 None。
fn decode_json_string(raw : String) -> String? {
  let parsed = @json.parse(raw.clamped_view()) catch { _ => return None }
  match parsed {
    String(text) => Some(text)
    _ => None
  }
}

///|
/// 仅对 `$.stdout` / `$.stderr` 的文本流差异计算 loc（CS-12）；其余返回 None。
fn field_diff_loc(field : FieldDiff) -> (Int32, Int32)? {
  let path = field.path()
  if path == "$.stdout" || path == "$.stderr" {
    let left = decode_json_string(field.expected())
    let right = decode_json_string(field.actual())
    match (left, right) {
      (Some(a), Some(b)) => first_diff_location(a, b)
      _ => None
    }
  } else {
    None
  }
}
