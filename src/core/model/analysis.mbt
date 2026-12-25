///|
/// 覆盖统计（docs/03-spec/verdict-rules.md VR-26 / CS-07…CS-09 / IP-14）。
/// 字段顺序：error_total, stdin_covered, checks_files, actions, argv_covered, env_covered,
///           checks_http, checks_exit, checks_stdout, checks_stderr
pub struct Coverage(
  Int32,
  Int32,
  Bool,
  Int32,
  Int32,
  Int32,
  Bool,
  Bool,
  Bool,
  Bool,
)

///|
/// 兼容构造（旧三参数）：用于只关心 error_total/has_stdin/checks_files 的调用方与测试。
pub fn Coverage::new(
  error_total : Int32,
  has_stdin : Bool,
  checks_files : Bool,
) -> Coverage {
  Coverage(
    error_total,
    if has_stdin {
      1
    } else {
      0
    },
    checks_files,
    0,
    0,
    0,
    false,
    false,
    false,
    false,
  )
}

///|
pub fn Coverage::error_total(self : Coverage) -> Int32 {
  self.0
}

///|
pub fn Coverage::has_stdin(self : Coverage) -> Bool {
  self.1 > 0
}

///|
pub fn Coverage::checks_files(self : Coverage) -> Bool {
  self.2
}

///|
pub fn Coverage::actions(self : Coverage) -> Int32 {
  self.3
}

///|
pub fn Coverage::argv_covered(self : Coverage) -> Int32 {
  self.4
}

///|
pub fn Coverage::stdin_covered(self : Coverage) -> Int32 {
  self.1
}

///|
pub fn Coverage::env_covered(self : Coverage) -> Int32 {
  self.5
}

///|
pub fn Coverage::checks_http(self : Coverage) -> Bool {
  self.6
}

///|
pub fn Coverage::checks_exit(self : Coverage) -> Bool {
  self.7
}

///|
pub fn Coverage::checks_stdout(self : Coverage) -> Bool {
  self.8
}

///|
pub fn Coverage::checks_stderr(self : Coverage) -> Bool {
  self.9
}

///|
fn non_empty_string(value : Json?) -> Bool {
  match value {
    Some(String(text)) => !text.trim().is_empty()
    _ => false
  }
}

///|
fn non_empty_container(value : Json?) -> Bool {
  match value {
    Some(Array(items)) => items.length() > 0
    Some(Object(map)) => map.length() > 0
    _ => false
  }
}

///|
fn has_key(map : Map[String, Json], key : String) -> Bool {
  match map.get(key) {
    Some(_) => true
    None => false
  }
}

///|
/// 从录制一侧统计真实覆盖数据（只做结构统计，不做判定）：
/// - dimensions：argv/stdin/env 在多少个 action 里被实际喂过（非空）；
/// - surfaces：录制是否校验了 files/http/exit/stdout/stderr；
/// - error_branches.total：expect 带 `error` 的 action 数。
pub fn summarize_coverage(
  expected : Array[String],
  check_files : Bool,
) -> Coverage raise EngineError {
  let mut error_total = 0
  let mut stdin_covered = 0
  let mut argv_covered = 0
  let mut env_covered = 0
  let mut actions = 0
  let mut files = check_files
  let mut http = false
  let mut exit_seen = false
  let mut stdout_seen = false
  let mut stderr_seen = false
  let mut index = 1
  while index < expected.length() {
    let value = @json.parse(expected[index].clamped_view()) catch {
      _ => raise error_invalid_format("action", "不是合法 JSON")
    }
    match value {
      Object(map) => {
        actions = actions + 1
        match map.get("expect") {
          Some(expect) =>
            match expect {
              Object(fields) => {
                if has_key(fields, "error") {
                  error_total = error_total + 1
                  exit_seen = true
                }
                if has_key(fields, "exit") {
                  exit_seen = true
                }
                if has_key(fields, "stdout") {
                  stdout_seen = true
                }
                if has_key(fields, "stderr") {
                  stderr_seen = true
                }
                if non_empty_container(fields.get("files")) {
                  files = true
                }
                if has_key(fields, "status") ||
                  has_key(fields, "headers") ||
                  has_key(fields, "body") {
                  http = true
                }
              }
              _ => ()
            }
          None => ()
        }
        match map.get("input") {
          Some(input) =>
            match input {
              Object(fields) => {
                if non_empty_container(fields.get("argv")) {
                  argv_covered = argv_covered + 1
                }
                if non_empty_string(fields.get("stdin")) {
                  stdin_covered = stdin_covered + 1
                }
                if non_empty_container(fields.get("env")) {
                  env_covered = env_covered + 1
                }
              }
              _ => ()
            }
          None => ()
        }
      }
      _ => ()
    }
    index = index + 1
  }
  Coverage(
    error_total, stdin_covered, files, actions, argv_covered, env_covered, http,
    exit_seen, stdout_seen, stderr_seen,
  )
}

///|
/// 覆盖分析结果：字段顺序 coverage, error_covered, evidence
pub struct CoverageAnalysis(Coverage, Int32, Array[(String, String)])

///|
pub fn CoverageAnalysis::coverage(self : CoverageAnalysis) -> Coverage {
  self.0
}

///|
pub fn CoverageAnalysis::error_covered(self : CoverageAnalysis) -> Int32 {
  self.1
}

///|
pub fn CoverageAnalysis::evidence(
  self : CoverageAnalysis,
) -> Array[(String, String)] {
  self.2
}

///|
/// CS-08：evidence 每条必须回指真实 case_id；无法回指的条目视为无效并丢弃。
pub fn valid_evidence(
  evidence : Array[(String, String)],
  known_ids : Array[String],
) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for pair in evidence {
    if known_ids.contains(pair.0) {
      out.push(pair)
    }
  }
  out
}

///|
/// 把 `expect.error` 归一成可读的类别名（字符串取其值，其它取 "error"）。
fn error_kind_of(value : Json?) -> String {
  match value {
    Some(String(text)) => if text.is_empty() { "error" } else { text }
    Some(_) => "error"
    None => "error"
  }
}

///|
/// IP-14：真实覆盖分析（CS-07…CS-09）。
/// `error_diff_cases` = 出现在 `error`/`error-missing` 差异里的 case_id（VR-26 口径）；
/// 返回 (coverage, error_covered, evidence)。evidence 只使用录制里真实存在的 case_id。
pub fn analyze_coverage(
  expected : Array[String],
  check_files : Bool,
  error_diff_cases : Array[String],
  observed~ : Bool,
) -> CoverageAnalysis raise EngineError {
  let coverage = summarize_coverage(expected, check_files)
  let mut covered_errors = 0
  let evidence : Array[(String, String)] = []
  let mut dim_argv_done = false
  let mut dim_stdin_done = false
  let mut dim_env_done = false
  let mut surface_files_done = false
  let mut surface_http_done = false
  let mut surface_exit_done = false
  let mut surface_stdout_done = false
  let mut surface_stderr_done = false
  let mut index = 1
  while index < expected.length() {
    let value = @json.parse(expected[index].clamped_view()) catch {
      _ => raise error_invalid_format("action", "不是合法 JSON")
    }
    match value {
      Object(map) => {
        let id = match map.get("id") {
          Some(String(text)) => text
          _ => ""
        }
        let mut expect_fields : Map[String, Json] = Map([])
        match map.get("expect") {
          Some(Object(fields)) => expect_fields = fields
          _ => ()
        }
        let mut input_fields : Map[String, Json] = Map([])
        match map.get("input") {
          Some(Object(fields)) => input_fields = fields
          _ => ()
        }
        if id != "" {
          if has_key(expect_fields, "error") {
            // 只有 observed 存在时才能声称错误分支已被覆盖（VR-26 口径：看 diff）
            if observed && !error_diff_cases.contains(id) {
              covered_errors = covered_errors + 1
              evidence.push(
                (
                  id,
                  "error-branch:" + error_kind_of(expect_fields.get("error")),
                ),
              )
            }
          }
          if non_empty_container(input_fields.get("argv")) && !dim_argv_done {
            dim_argv_done = true
            evidence.push((id, "dimension:argv"))
          }
          if non_empty_string(input_fields.get("stdin")) && !dim_stdin_done {
            dim_stdin_done = true
            evidence.push((id, "dimension:stdin"))
          }
          if non_empty_container(input_fields.get("env")) && !dim_env_done {
            dim_env_done = true
            evidence.push((id, "dimension:env"))
          }
          if non_empty_container(expect_fields.get("files")) &&
            !surface_files_done {
            surface_files_done = true
            evidence.push((id, "surface:files"))
          }
          if (
              has_key(expect_fields, "status") ||
              has_key(expect_fields, "headers") ||
              has_key(expect_fields, "body")
            ) &&
            !surface_http_done {
            surface_http_done = true
            evidence.push((id, "surface:http"))
          }
          if (has_key(expect_fields, "exit") || has_key(expect_fields, "error")) &&
            !surface_exit_done {
            surface_exit_done = true
            evidence.push((id, "surface:exit"))
          }
          if has_key(expect_fields, "stdout") && !surface_stdout_done {
            surface_stdout_done = true
            evidence.push((id, "surface:stdout"))
          }
          if has_key(expect_fields, "stderr") && !surface_stderr_done {
            surface_stderr_done = true
            evidence.push((id, "surface:stderr"))
          }
        }
      }
      _ => ()
    }
    index = index + 1
  }
  CoverageAnalysis(coverage, covered_errors, evidence)
}

///|
/// 从差异列表里取出 `error`/`error-missing` 的 case_id（去重、保序；VR-26 口径）。
pub fn error_diff_case_ids(cases : Array[CaseDiff]) -> Array[String] {
  let ids : Array[String] = []
  for c in cases {
    let kind = c.kind().to_string()
    if (kind == "error" || kind == "error-missing") &&
      !ids.contains(c.case_id()) {
      ids.push(c.case_id())
    }
  }
  ids
}

///|
/// 由覆盖统计与差异结果生成 `not_proven` 维度（VR-26/VR-27）。
/// `fuzz_ran` 为 false 时必须输出"未做"。
pub fn not_proven_from(
  coverage : Coverage,
  cases_with_error_diff : Int32,
  fuzz_ran : Bool,
) -> NotProven {
  let total = coverage.error_total()
  let covered = if total == 0 {
    0
  } else {
    let uncovered = if cases_with_error_diff > total {
      total
    } else {
      cases_with_error_diff
    }
    total - uncovered
  }
  let dimensions : Array[String] = []
  if coverage.argv_covered() == 0 {
    dimensions.push("argv")
  }
  if !coverage.has_stdin() {
    dimensions.push("stdin")
  }
  if coverage.env_covered() == 0 {
    dimensions.push("env")
  }
  let surfaces : Array[String] = []
  if !coverage.checks_files() {
    surfaces.push("files")
  }
  if !coverage.checks_http() {
    surfaces.push("http")
  }
  if !coverage.checks_stderr() {
    surfaces.push("stderr")
  }
  if !coverage.checks_exit() {
    surfaces.push("exit")
  }
  if !coverage.checks_stdout() {
    surfaces.push("stdout")
  }
  NotProven::new(covered, total, dimensions, surfaces, fuzz_ran)
}

///|
/// 新输入探测的汇总（VR-26 ④）：是否跑过、跑了多少、发现多少不一致、属于哪个 target
/// （target 空串 = 未指定，兼容构造与旧调用）。
pub struct FuzzSummary(Bool, Int32, Int32, String)

///|
pub fn FuzzSummary::new(
  ran : Bool,
  cases : Int32,
  mismatches : Int32,
  target~ : String = "",
) -> FuzzSummary {
  FuzzSummary(ran, cases, mismatches, target)
}

///|
pub fn FuzzSummary::ran(self : FuzzSummary) -> Bool {
  self.0
}

///|
pub fn FuzzSummary::cases(self : FuzzSummary) -> Int32 {
  self.1
}

///|
pub fn FuzzSummary::mismatches(self : FuzzSummary) -> Int32 {
  self.2
}

///|
pub fn FuzzSummary::target(self : FuzzSummary) -> String {
  self.3
}

///|
/// target 作用域：只对同一 target 的评估生效（target 未指定时兼容任意 target）；
/// 不同 target → 视为未跑（不跨 target 冒充）；未跑直接原样返回。
pub fn FuzzSummary::for_target(
  self : FuzzSummary,
  target : String,
) -> FuzzSummary {
  if !self.0 {
    return self
  }
  if self.3 == "" || self.3 == target {
    self
  } else {
    FuzzSummary::none()
  }
}

///|
pub fn FuzzSummary::none() -> FuzzSummary {
  FuzzSummary(false, 0, 0, "")
}

///|
/// 由探测汇总生成第四维度文案（VR-26 ④ / VR-27）
pub fn fuzz_line(summary : FuzzSummary) -> String {
  if !summary.ran() {
    "新输入探测：未做"
  } else if summary.cases() == 0 {
    // 跑了但零样本：不能宣称已验证（VR-27）
    "新输入探测：无法计算（0 条新输入）"
  } else if summary.mismatches() > 0 {
    "新输入探测：已运行 \{summary.cases()} 条，发现 \{summary.mismatches()} 处不一致"
  } else {
    "新输入探测：已运行 \{summary.cases()} 条，无不一致"
  }
}

///|
fn dimension_json(name : String, covered : Int32, total : Int32) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["name"] = Json::string(name)
  obj["covered"] = Json::number(covered.to_double())
  obj["total"] = Json::number(total.to_double())
  Json::object(obj)
}

///|
fn surface_json(name : String, checked : Bool) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["name"] = Json::string(name)
  obj["checked"] = Json::boolean(checked)
  Json::object(obj)
}

///|
/// CS-07…CS-09：覆盖/置信度的机器可读形态（IP-14 真实数据）。
/// 结构：`{schema:"moonbit-anything/coverage@1", unit, target, observed, error_branches{covered,total},
/// dimensions[{name,covered,total}], surfaces[{name,checked}], evidence[{case_id,supports}], fuzz{ran,cases,mismatches,status}}`。
pub fn coverage_json(
  unit~ : String,
  target~ : String,
  coverage~ : Coverage,
  error_covered~ : Int32,
  evidence~ : Array[(String, String)],
  observed~ : Bool,
  fuzz~ : FuzzSummary,
) -> Json {
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/coverage@1")
  root["unit"] = Json::string(unit)
  root["target"] = Json::string(target)
  root["observed"] = Json::boolean(observed)
  let total = coverage.error_total()
  let covered = if error_covered > total { total } else { error_covered }
  let branches : Map[String, Json] = Map([])
  branches["covered"] = Json::number(covered.to_double())
  branches["total"] = Json::number(total.to_double())
  root["error_branches"] = Json::object(branches)
  let actions = coverage.actions()
  let dimensions : Array[Json] = [
    dimension_json("argv", coverage.argv_covered(), actions),
    dimension_json("stdin", coverage.stdin_covered(), actions),
    dimension_json("env", coverage.env_covered(), actions),
  ]
  root["dimensions"] = Json::array(dimensions)
  let surfaces : Array[Json] = [
    surface_json("files", coverage.checks_files()),
    surface_json("http", coverage.checks_http()),
    surface_json("exit", coverage.checks_exit()),
    surface_json("stdout", coverage.checks_stdout()),
    surface_json("stderr", coverage.checks_stderr()),
  ]
  root["surfaces"] = Json::array(surfaces)
  let evidence_items : Array[Json] = []
  for pair in evidence {
    let item : Map[String, Json] = Map([])
    item["case_id"] = Json::string(pair.0)
    item["supports"] = Json::string(pair.1)
    evidence_items.push(Json::object(item))
  }
  root["evidence"] = Json::array(evidence_items)
  let fuzz_obj : Map[String, Json] = Map([])
  fuzz_obj["ran"] = Json::boolean(fuzz.ran())
  fuzz_obj["cases"] = Json::number(fuzz.cases().to_double())
  fuzz_obj["mismatches"] = Json::number(fuzz.mismatches().to_double())
  fuzz_obj["status"] = Json::string(if fuzz.ran() { "ran" } else { "not run" })
  root["fuzz"] = Json::object(fuzz_obj)
  Json::object(root)
}
