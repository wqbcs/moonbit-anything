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
        truncate_context_line(field.expected()) +
        " actual=" +
        truncate_context_line(field.actual()) +
        loc_suffix,
      )
      // CS-25：文本流/HTTP body 差异追加 unified 风格上下文（基于 core/diff）
      for context_line in context_lines_for_field(field) {
        lines.push(context_line)
      }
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
/// CS-12（IP-08 解禁）：`loc` 适用于任何 expected/actual 均可解码为 JSON 字符串的字段差异
/// （`$.stdout`/`$.stderr`、`body-field`、`http-header` 的字符串值）：行列为首差异位置，
/// 按解码后文本的 UTF-16 code unit 计（1-based）。非字符串值（数字/布尔/对象/数组/哨兵）不产出 loc。
fn field_diff_loc(field : FieldDiff) -> (Int32, Int32)? {
  let left = decode_json_string(field.expected())
  let right = decode_json_string(field.actual())
  match (left, right) {
    (Some(a), Some(b)) => first_diff_location(a, b)
    _ => None
  }
}

///|
/// CS-25：人读上下文行上限（行长度截断）
fn truncate_context_line(line : String) -> String {
  if line.length() > 120 {
    line[:120].to_owned() + "…"
  } else {
    line
  }
}

///|
/// 把文本切成行；末尾换行产生的空尾元素丢弃（避免出现假的空 +/- 行）。
fn split_context_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  for raw in text.split("\n") {
    out.push(raw.to_owned())
  }
  if out.length() > 1 && out[out.length() - 1].is_empty() {
    let trimmed : Array[String] = []
    let last = out.length() - 1
    let mut i = 0
    while i < last {
      trimmed.push(out[i])
      i = i + 1
    }
    return trimmed
  }
  out
}

///|
/// 单行对比时的可见转义（避免把整段塞进一行时丢失换行信息）
fn escape_context(text : String) -> String {
  text.replace_all(old="\r", new="\\r").replace_all(old="\n", new="\\n")
}

///|
/// CS-25：对 `$.stdout` / `$.stderr` / `$.body`（可解码为字符串的文本差异）产出
/// unified 风格上下文块（`@@ -a,b +c,d @@` + `-`/`+`/` ` 行），基于 `core/diff`（Myers）。
/// 规则：context=2 行；最多 3 个差异块（超出追加省略提示）；每行截断 120 字符。
fn context_lines_for_field(field : FieldDiff) -> Array[String] {
  let path = field.path()
  if path != "$.stdout" && path != "$.stderr" && path != "$.body" {
    return []
  }
  let left = decode_json_string(field.expected())
  let right = decode_json_string(field.actual())
  match (left, right) {
    (Some(a), Some(b)) => {
      if a == b {
        return []
      }
      let out : Array[String] = []
      let old_lines = split_context_lines(a)
      let new_lines = split_context_lines(b)
      let d = @diff.Diff::Diff(
        old=old_lines[:],
        new=new_lines[:],
        algorithm=@diff.Myers,
      )
      let hunks = d.group(context=2)
      if hunks.length() == 0 {
        out.push("  -" + truncate_context_line(escape_context(a)))
        out.push("  +" + truncate_context_line(escape_context(b)))
        return out
      }
      let limit = if hunks.length() > 3 { 3 } else { hunks.length() }
      let mut i = 0
      while i < limit {
        let rendered = hunks[i].render(show=fn(line : String) -> String {
          truncate_context_line(line)
        })
        for raw in rendered.split("\n") {
          let line = raw.to_owned()
          if !line.is_empty() {
            out.push("  " + line)
          }
        }
        i = i + 1
      }
      if hunks.length() > limit {
        out.push(
          "  … 省略 " +
          (hunks.length() - limit).to_string() +
          " 个差异块",
        )
      }
      out
    }
    _ => []
  }
}

///|
/// 工具链元数据（report@1 的 `toolchain` 字段）：版本由调用方注入，不得硬编码（R-02/VC-09）。
pub fn toolchain_json(
  moon_version~ : String,
  mbt_any_version~ : String,
) -> Json {
  Json::object(
    Map([
      ("moon", Json::string(moon_version)),
      ("mbt_any", Json::string(mbt_any_version)),
    ]),
  )
}

///|
/// 从单 target 报告里取 `verdict`（无法识别一律按 error）。
pub fn verdict_of_report(report : Json) -> Verdict {
  match report {
    Object(map) =>
      match map.get("verdict") {
        Some(String(text)) =>
          match text {
            "pass" => Verdict::Pass
            "fail" => Verdict::Fail
            _ => Verdict::Error
          }
        _ => Verdict::Error
      }
    _ => Verdict::Error
  }
}

///|
/// VR-29 / CS-22：`gate --target all` 的分组报告（CS-04：只含 `targets`，不得混用 `target`）。
/// 返回 (顶层最差 verdict, 分组 JSON)。
pub fn group_target_reports(
  unit~ : String,
  targets~ : Array[(String, Json)],
) -> (Verdict, Json) {
  let mut overall = Verdict::Pass
  let grouped : Map[String, Json] = Map([])
  for entry in targets {
    overall = worst(overall, verdict_of_report(entry.1))
    grouped[entry.0] = entry.1
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/report@1")
  top["unit"] = Json::string(unit)
  top["verdict"] = Json::string(overall.to_string())
  top["targets"] = Json::object(grouped)
  (overall, Json::object(top))
}

///|
/// ER-07/ER-08：`--json` 错误形态的 report@1。必填字段齐全（counts 全 0）；
/// `error.context` 只保留白名单四类键：file / line / case_id / command。
pub fn error_report_json(
  unit~ : String,
  target~ : String,
  code~ : String,
  message~ : String,
  context? : Array[(String, String)],
  not_proven~ : Array[String],
  toolchain~ : Json,
) -> Json {
  let allowed : Array[String] = ["file", "line", "case_id", "command"]
  let context_map : Map[String, Json] = Map([])
  match context {
    Some(pairs) =>
      for pair in pairs {
        if allowed.contains(pair.0) {
          context_map[pair.0] = Json::string(pair.1)
        }
      }
    None => ()
  }
  let counts : Map[String, Json] = Map([])
  counts["cases"] = Json::number(0.0)
  counts["matched"] = Json::number(0.0)
  counts["diff"] = Json::number(0.0)
  counts["skipped"] = Json::number(0.0)
  counts["fallback"] = Json::number(0.0)
  let np : Array[Json] = []
  for line in not_proven {
    np.push(Json::string(line))
  }
  let error_obj : Map[String, Json] = Map([])
  error_obj["code"] = Json::string(code)
  error_obj["message"] = Json::string(message)
  if context_map.length() > 0 {
    error_obj["context"] = Json::object(context_map)
  }
  let loosened : Array[Json] = []
  let skipped : Array[Json] = []
  let diffs : Array[Json] = []
  let warnings : Array[Json] = []
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/report@1")
  top["unit"] = Json::string(unit)
  top["target"] = Json::string(target)
  top["verdict"] = Json::string("error")
  top["error"] = Json::object(error_obj)
  top["counts"] = Json::object(counts)
  top["loosened"] = Json::array(loosened)
  top["not_proven"] = Json::array(np)
  top["skipped_reasons"] = Json::array(skipped)
  top["diffs"] = Json::array(diffs)
  top["warnings"] = Json::array(warnings)
  top["toolchain"] = toolchain
  Json::object(top)
}

///|
/// W51 / PM-03 / ADR-0015：当前里程碑 M3 平台矩阵中 Windows × native 为 E（实验）；
/// 其余已支持组合（js 任意 OS、native Linux/macOS）为 S。升级里程碑时同步 platform-matrix 与本函数。
pub fn is_experimental_platform(os_windows : Bool, target : String) -> Bool {
  os_windows && target == "native"
}

///|
/// W51 / PM-03 / ADR-0015：在 report@1 顶层标注 `experimental: true`（仅当组合为 E）。
/// 未启用时原样返回；不修改其它字段（向后兼容，只增不改）。
pub fn mark_experimental(report : Json, experimental : Bool) -> Json {
  if !experimental {
    return report
  }
  match report {
    Object(map) => {
      let copy : Map[String, Json] = Map([])
      for entry in map {
        copy[entry.0] = entry.1
      }
      copy["experimental"] = Json::boolean(true)
      Json::object(copy)
    }
    _ => report
  }
}

///|
/// W110 / CS-115：ER-15 错误报告的 target 合并规则——显式 `--target`（非空白）优先，
/// 否则采用命令从录制 header / manifest 解析出的 target；两侧空白均视为未知（返回空串）。
pub fn error_target_merged(explicit : String, detected : String) -> String {
  if !explicit.trim().is_empty() {
    explicit
  } else {
    detected.trim().to_owned()
  }
}

///|
/// W141 / CS-146：从引擎错误消息里提取 `第 N 行` 的行号（ER-08 `context.line` 来源）。
/// 只认「第 <十进制数字> 行」形式且 N > 0；找不到返回 `None`（不伪造行号）。
pub fn error_line_from_message(message : String) -> Int32? {
  let len = message.length()
  let mut i = 0
  while i + 3 < len {
    if message[i] == '第' && message[i + 1] == ' ' {
      let mut j = i + 2
      let mut value = 0
      let mut digits = 0
      while j < len && message[j] >= '0' && message[j] <= '9' {
        value = value * 10 + (message[j] - '0').to_int()
        digits += 1
        j += 1
      }
      if digits > 0 &&
        value > 0 &&
        j + 1 < len &&
        message[j] == ' ' &&
        message[j + 1] == '行' {
        return Some(value)
      }
    }
    i += 1
  }
  None
}

///|
/// W142 / CS-147：`InvalidFormat` 的 loc 唯一对应单元目录下文件名时返回该文件名，
/// 作为 ER-08 `error.context.file`（由 `main.die_engine` 自动写入）。
/// 无法唯一确定文件（如 `recording`/`observed`/`action`/`header`）返回 `None`（不伪造）。
pub fn error_file_from_location(location : String) -> String? {
  match location {
    "manifest" => Some("manifest.json")
    "contract" => Some("contract.json")
    "known-diffs" => Some("known-diffs.jsonl")
    "fuzz.json" => Some("fuzz.json")
    _ =>
      if location.has_prefix("fuzz.") && location.has_suffix(".json") {
        Some(location)
      } else if location.contains("/") || location.contains("\\") {
        // W144 / CS-149：loc 本身是文件路径（如 `<dir>/recording.jsonl`）
        Some(location)
      } else {
        None
      }
  }
}
