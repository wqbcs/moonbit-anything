///|
/// 递归判断 JSON 中是否还有 CR 字符（用于报告 `loosened:["crlf"]`，VR-02）
fn contains_cr(value : Json) -> Bool {
  match value {
    String(text) => text.replace_all(old="\r", new="") != text
    Array(items) => {
      for item in items {
        if contains_cr(item) {
          return true
        }
      }
      false
    }
    Object(map) => {
      for entry in map {
        if contains_cr(entry.1) {
          return true
        }
      }
      false
    }
    _ => false
  }
}

///|
/// 递归判断 JSON 字符串里是否含 ANSI ESC（用于报告 `loosened:["ansi"]`）
fn contains_esc(value : Json) -> Bool {
  match value {
    String(text) => {
      let esc = match (27).to_char() {
        Some(ch) => String::from_array([ch])
        None => ""
      }
      esc != "" && text.replace_all(old=esc, new="") != text
    }
    Array(items) => {
      for item in items {
        if contains_esc(item) {
          return true
        }
      }
      false
    }
    Object(map) => {
      for entry in map {
        if contains_esc(entry.1) {
          return true
        }
      }
      false
    }
    _ => false
  }
}

///|
/// CS-50 / VR-02：判断动作行是否引用路径占位符或已知环境根（用于 `loosened:["paths"]`）。
fn any_path_reference(lines : Array[String], roots : PathRoots) -> Bool {
  let mut index = 1
  while index < lines.length() {
    let line = lines[index]
    if line.contains("$HOME") ||
      line.contains("$ROOT") ||
      line.contains("$TMP") ||
      (roots.0 != "" && line.contains(roots.0)) ||
      (roots.1 != "" && line.contains(roots.1)) ||
      (roots.2 != "" && line.contains(roots.2)) {
      return true
    }
    index = index + 1
  }
  false
}

///|
/// W40 / VR-01 第 7 步：header 是否声明了某非确定维度。
fn header_declares_dimension(line : String, name : String) -> Bool {
  let header = parse_header(line) catch { _ => return false }
  header.has_nondeterminism(name)
}

///|
/// W40 / VR-02：动作行是否命中耗时数字（`ms`）或内存数字（`mb`）。
fn lines_have_metric(lines : Array[String], metric : String) -> Bool {
  let mut index = 1
  while index < lines.length() {
    let line = lines[index]
    let normalized = if metric == "elapsed" {
      normalize_elapsed_numbers(line)
    } else {
      normalize_memory_numbers(line)
    }
    if normalized != line {
      return true
    }
    index = index + 1
  }
  false
}

///|
/// 判断录制/观测里是否含易变 HTTP 头（用于 `loosened:["http-headers"]`）
fn has_volatile_headers(lines : Array[String]) -> Bool {
  let mut index = 1
  while index < lines.length() {
    let parsed : Json? = Some(@json.parse(lines[index].clamped_view())) catch {
      _ => None
    }
    match parsed {
      Some(Object(map)) =>
        match map.get("expect") {
          Some(Object(expect)) =>
            match expect.get("headers") {
              Some(Object(headers)) =>
                for entry in headers {
                  let name = entry.0.to_lower()
                  if name == "date" ||
                    name == "etag" ||
                    name == "set-cookie" ||
                    name == "server" ||
                    name == "content-length" {
                    return true
                  }
                }
              _ => ()
            }
          _ => ()
        }
      _ => ()
    }
    index = index + 1
  }
  false
}

///|
fn any_esc(lines : Array[String]) -> Bool {
  let mut index = 1
  while index < lines.length() {
    let parsed : Json? = Some(@json.parse(lines[index].clamped_view())) catch {
      _ => None
    }
    match parsed {
      Some(Object(map)) =>
        match map.get("expect") {
          Some(expect) => if contains_esc(expect) { return true }
          None => ()
        }
      _ => ()
    }
    index = index + 1
  }
  false
}

///|
fn any_cr(lines : Array[String]) -> Bool {
  let mut index = 1
  while index < lines.length() {
    let parsed : Json? = Some(@json.parse(lines[index].clamped_view())) catch {
      _ => None
    }
    match parsed {
      Some(Object(map)) =>
        match map.get("expect") {
          Some(expect) => if contains_cr(expect) { return true }
          None => ()
        }
      _ => ()
    }
    index = index + 1
  }
  false
}

///|
/// 一次评估的完整结果：字段顺序 verdict, report, not_proven, counts
pub struct Evaluation(Verdict, Json, Array[String], Counts, Array[CaseDiff])

///|
pub fn Evaluation::new(
  verdict : Verdict,
  report : Json,
  not_proven : Array[String],
  counts : Counts,
  cases : Array[CaseDiff],
) -> Evaluation {
  Evaluation(verdict, report, not_proven, counts, cases)
}

///|
/// 兼容构造：没有差异条目时使用（测试与 smoke 场景）
pub fn Evaluation::without_cases(
  verdict : Verdict,
  report : Json,
  not_proven : Array[String],
  counts : Counts,
) -> Evaluation {
  let empty : Array[CaseDiff] = []
  Evaluation(verdict, report, not_proven, counts, empty)
}

///|
pub fn Evaluation::verdict(self : Evaluation) -> Verdict {
  self.0
}

///|
pub fn Evaluation::report(self : Evaluation) -> Json {
  self.1
}

///|
pub fn Evaluation::not_proven(self : Evaluation) -> Array[String] {
  self.2
}

///|
pub fn Evaluation::counts(self : Evaluation) -> Counts {
  self.3
}

///|
pub fn Evaluation::cases(self : Evaluation) -> Array[CaseDiff] {
  self.4
}

///|
fn actions_of(lines : Array[String]) -> Int32 {
  if lines.length() == 0 {
    0
  } else {
    lines.length() - 1
  }
}

///|
fn expected_ids_of(lines : Array[String]) -> Array[String] {
  let ids : Array[String] = []
  let mut index = 1
  while index < lines.length() {
    let parsed : Json? = Some(@json.parse(lines[index].clamped_view())) catch {
      _ => None
    }
    match parsed {
      Some(Object(map)) =>
        match map.get("id") {
          Some(String(text)) => ids.push(text)
          _ => ()
        }
      _ => ()
    }
    index = index + 1
  }
  ids
}

///|
fn unique_case_count(
  expected_ids : Array[String],
  diffs : Array[CaseDiff],
) -> Int32 {
  let seen : Array[String] = []
  for diff in diffs {
    let id = diff.case_id()
    if expected_ids.contains(id) && !seen.contains(id) {
      seen.push(id)
    }
  }
  seen.length()
}

///|
fn count_error_kind(diffs : Array[CaseDiff]) -> Int32 {
  let seen : Array[String] = []
  for diff in diffs {
    let name = diff.kind().to_string()
    if (name == "error" || name == "error-missing") &&
      !seen.contains(diff.case_id()) {
      seen.push(diff.case_id())
    }
  }
  seen.length()
}

///|
/// 端到端（纯函数，无 IO）：录制 → 比对 → 豁免 → 裁决 → 报告 + not_proven。
/// ADR-0008：本函数不碰进程与网络，driver 负责产出 observed 行。
pub fn evaluate(
  expected : Array[String],
  observed : Array[String],
  exemptions : Array[Exemption],
  accepted_count : Int32,
  build_ok : Bool,
  tests_ok : Bool,
  moon_version~ : String,
  mbt_any_version~ : String,
  skips? : Array[(String, String)],
  fallbacks? : Array[String],
  allow_fallback? : Bool,
  port_source? : String,
  fuzz? : FuzzSummary,
  roots? : PathRoots,
  strict? : Bool,
  tolerance? : Double,
  build_detail? : String,
  manifest_nondeterministic? : Array[String],
  manifest_moon_version? : String,
  stage_hook? : (String, String) -> Unit,
) -> Evaluation raise EngineError {
  let is_strict = match strict {
    Some(flag) => flag
    None => false
  }
  let skip_list = match skips {
    Some(items) => items
    None => []
  }
  let fallback_list = match fallbacks {
    Some(items) => items
    None => []
  }
  let allow_fb = match allow_fallback {
    Some(flag) => flag
    None => false
  }
  let path_roots = match roots {
    Some(value) => value
    None => PathRoots::none()
  }
  let tol = match tolerance {
    Some(value) => value
    None => 1.0e-9
  }
  // W154 / CS-159：ER-10 进度阶段事件（模型保持纯函数：只发事件，不取时间、不写终端）
  match stage_hook {
    Some(hook) => hook("compare", "begin")
    None => ()
  }
  let diffs = diff_recordings(
    expected,
    observed,
    roots=path_roots,
    strict=is_strict,
    tolerance=tol,
  )
  match stage_hook {
    Some(hook) => hook("compare", "end")
    None => ()
  }
  // VR-30：构建/测试失败必须在差异列表里可见（kind=build，附首条错误/摘要）
  if !build_ok || !tests_ok {
    let fields : Array[FieldDiff] = []
    match build_detail {
      Some(detail) =>
        if !detail.is_empty() {
          fields.push(FieldDiff::new("$.build", "ok", detail))
        }
      None => ()
    }
    diffs.push(CaseDiff::new("", Build, fields))
  }
  // VR-05：差异按 (case_id 升序, kind 字典序) 输出
  diffs.sort_by(fn(a : CaseDiff, b : CaseDiff) -> Int32 {
    if a.case_id() < b.case_id() {
      -1
    } else if a.case_id() > b.case_id() {
      1
    } else if a.kind().to_string() < b.kind().to_string() {
      -1
    } else if a.kind().to_string() > b.kind().to_string() {
      1
    } else {
      0
    }
  })
  let cases = actions_of(expected)
  // extra 用例不在 expected 中，不能扣减 matched；只统计 expected 侧命中的差异用例
  let expected_ids : Array[String] = expected_ids_of(expected)
  // VR-28：跳过项只统计 expected 侧存在的用例
  let skipped_reasons : Array[(String, String)] = []
  for skip in skip_list {
    if expected_ids.contains(skip.0) {
      skipped_reasons.push(skip)
    }
  }
  // VR-17：回退到原程序的用例单独计数；默认不允许
  let fallback_cases : Array[String] = []
  for id in fallback_list {
    if expected_ids.contains(id) && !fallback_cases.contains(id) {
      fallback_cases.push(id)
    }
  }
  let fallback_violation = fallback_cases.length() > 0 && !allow_fb
  // 跳过项不应再被当作 missing：把对应差异从列表里剔除（VR-28）
  let skip_ids : Array[String] = []
  for skip in skipped_reasons {
    skip_ids.push(skip.0)
  }
  let effective_diffs : Array[CaseDiff] = []
  for diff in diffs {
    if !skip_ids.contains(diff.case_id()) {
      effective_diffs.push(diff)
    }
  }
  // W44 / CS-56：skipped 用例不计入裁决（先剔除再 judge，避免 verdict=fail 但 diffs=[] 矛盾）
  match stage_hook {
    Some(hook) => hook("judge", "begin")
    None => ()
  }
  let outcome = judge(
    effective_diffs, exemptions, accepted_count, build_ok, tests_ok, true,
  )
  match stage_hook {
    Some(hook) => hook("judge", "end")
    None => ()
  }
  // VR-12：豁免面 >20% 必须在报告与 not_proven 中可见
  let exemption_warning = outcome.warning()
  let diff_cases = unique_case_count(expected_ids, effective_diffs)
  let skipped = skipped_reasons.length()
  let base = if cases >= diff_cases + skipped {
    cases - diff_cases - skipped
  } else {
    0
  }
  let matched = base
  let counts = Counts::new(
    cases,
    matched,
    diff_cases,
    skipped,
    fallback_cases.length(),
  )
  let mut verdict = outcome.verdict()
  if fallback_violation {
    verdict = Verdict::Fail
  }
  if !counts.is_consistent() {
    verdict = Verdict::Error
  }
  let coverage = summarize_coverage(expected, false)
  let error_diffs = count_error_kind(diffs)
  let np = not_proven_from(coverage, error_diffs, false)
  let not_proven_lines = np.lines()
  let fuzz_summary = match fuzz {
    Some(summary) => summary
    None => FuzzSummary::none()
  }
  // VR-26 ④：第四维度以实际探测结果为准，不得恒定写"未做"
  if not_proven_lines.length() >= 4 {
    not_proven_lines[3] = fuzz_line(fuzz_summary)
  }
  if fuzz_summary.mismatches() > 0 && verdict.to_string() != "error" {
    // 新输入上出现行为不一致，属确定失败
    verdict = Verdict::Fail
  }
  // R-02/VC-09：工具链版本必须由调用方注入，不得硬编码
  let toolchain = Json::object(
    Map([
      ("moon", Json::string(moon_version)),
      ("mbt_any", Json::string(mbt_any_version)),
    ]),
  )
  let unit = match parse_header(expected[0]) {
    header => header.unit()
  }
  let target = match parse_header(expected[0]) {
    header => header.target()
  }
  // VR-19：端口源码出现 ≥3 个录制字面量 → 疑似硬编码，必须让 gate 失败并可复核
  let warnings : Array[Json] = []
  if exemption_warning {
    let warning : Map[String, Json] = Map([])
    warning["code"] = Json::string("exemption-ratio")
    warning["message"] = Json::string("豁免条目占比超过 20%")
    warnings.push(Json::object(warning))
  }
  let mut hardcode_suspected = false
  match port_source {
    Some(source) => {
      let hits = scan_hits(source, expected)
      if hits.length() >= 3 {
        hardcode_suspected = true
        let literals : Array[Json] = []
        for hit in hits {
          literals.push(Json::string(hit.literal()))
        }
        let warning : Map[String, Json] = Map([])
        warning["code"] = Json::string("suspected-hardcode")
        warning["count"] = Json::number(hits.length().to_double())
        warning["literals"] = Json::array(literals)
        warnings.push(Json::object(warning))
        not_proven_lines.push(
          "疑似硬编码：\{hits.length()} 个录制字面量出现在端口源码",
        )
      }
    }
    None => ()
  }
  if hardcode_suspected && verdict.to_string() != "error" {
    verdict = Verdict::Fail
  }
  // MF-13 / CS-52：manifest.nondeterministic 与录制 header 不一致 → 以录制为准并警告
  match manifest_nondeterministic {
    Some(manifest_dims) =>
      if expected.length() > 0 {
        let header_dims = parse_header(expected[0]).nondeterministic()
        if !nondeterminism_matches(manifest_dims, header_dims) {
          let message = "manifest.nondeterministic 与录制 header 不一致（以录制为准；MF-13）"
          not_proven_lines.push(message)
          let warning : Map[String, Json] = Map([])
          warning["code"] = Json::string("nondeterministic-mismatch")
          warning["message"] = Json::string(message)
          warnings.push(Json::object(warning))
        }
      }
    None => ()
  }
  // MF-11 / CS-55：manifest.toolchain.moon 与当前工具链不一致 → 只告警（warning + not_proven）
  // CORE-013：当前版本探测失败（unknown / 空）时无法比较，不得下"不一致"的结论
  match manifest_moon_version {
    Some(manifest_moon) =>
      if manifest_moon != "" && manifest_moon != moon_version {
        if moon_version == "unknown" || moon_version == "" {
          let message = "当前工具链版本无法探测（current=unknown），未比较 manifest.toolchain.moon=" +
            manifest_moon +
            "（只告警；MF-11）"
          not_proven_lines.push(message)
          let warning : Map[String, Json] = Map([])
          warning["code"] = Json::string("toolchain-unknown")
          warning["message"] = Json::string(message)
          warnings.push(Json::object(warning))
        } else {
          let message = "manifest.toolchain.moon 与当前工具链不一致（manifest=" +
            manifest_moon +
            ", current=" +
            moon_version +
            "；只告警；MF-11）"
          not_proven_lines.push(message)
          let warning : Map[String, Json] = Map([])
          warning["code"] = Json::string("toolchain-mismatch")
          warning["message"] = Json::string(message)
          warnings.push(Json::object(warning))
        }
      }
    None => ()
  }
  let loosened : Array[String] = []
  // VR-02 / VR-03：strict 下 1–4/6–10 未放行，不得登记；仅第 5 步（paths）在 strict 也生效
  if !is_strict && (any_cr(expected) || any_cr(observed)) {
    loosened.push("crlf")
  }
  if !is_strict && (any_esc(expected) || any_esc(observed)) {
    loosened.push("ansi")
  }
  if !is_strict &&
    (has_volatile_headers(expected) || has_volatile_headers(observed)) {
    loosened.push("http-headers")
  }
  if any_path_reference(expected, path_roots) ||
    any_path_reference(observed, path_roots) {
    loosened.push("paths")
  }
  if !is_strict &&
    (
      header_declares_dimension(expected[0], "elapsed") ||
      header_declares_dimension(observed[0], "elapsed")
    ) &&
    (
      lines_have_metric(expected, "elapsed") ||
      lines_have_metric(observed, "elapsed")
    ) {
    loosened.push("elapsed")
  }
  if !is_strict &&
    (
      header_declares_dimension(expected[0], "memory") ||
      header_declares_dimension(observed[0], "memory")
    ) &&
    (
      lines_have_metric(expected, "memory") ||
      lines_have_metric(observed, "memory")
    ) {
    loosened.push("memory")
  }
  if exemption_warning {
    // VR-12：置顶，避免被"通过"掩盖
    not_proven_lines.insert(
      0,
      "豁免面过大：已接受 \{exemptions.length()} 条已知差异（>20%）",
    )
  }
  let report = build_report(
    unit~,
    target~,
    verdict~,
    counts=[
      counts.cases(),
      counts.matched(),
      counts.diff(),
      counts.skipped(),
      counts.fallback(),
    ],
    loosened~,
    not_proven=not_proven_lines,
    skipped_reasons~,
    diffs=effective_diffs,
    toolchain~,
    warnings~,
  )
  Evaluation::new(verdict, report, not_proven_lines, counts, effective_diffs)
}
