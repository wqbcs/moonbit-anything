///|
/// 覆盖统计（docs/03-spec/verdict-rules.md VR-26 的第①③维度）
/// 字段顺序：error_total, has_stdin, checks_files
pub struct Coverage(Int32, Bool, Bool)

///|
pub fn Coverage::new(
  error_total : Int32,
  has_stdin : Bool,
  checks_files : Bool,
) -> Coverage {
  Coverage(error_total, has_stdin, checks_files)
}

///|
pub fn Coverage::error_total(self : Coverage) -> Int32 {
  self.0
}

///|
pub fn Coverage::has_stdin(self : Coverage) -> Bool {
  self.1
}

///|
pub fn Coverage::checks_files(self : Coverage) -> Bool {
  self.2
}

///|
/// 从录制一侧统计"是否存在错误分支、是否喂过 stdin、是否校验了文件副作用"。
/// 只做结构统计，不做判定。
pub fn summarize_coverage(
  expected : Array[String],
  check_files : Bool,
) -> Coverage raise EngineError {
  let mut error_total = 0
  let mut has_stdin = false
  let mut index = 1
  while index < expected.length() {
    let value = @json.parse(expected[index].clamped_view()) catch {
      _ => raise error_invalid_format("action", "不是合法 JSON")
    }
    match value {
      Object(map) => {
        match map.get("expect") {
          Some(expect) =>
            match expect {
              Object(fields) =>
                match fields.get("error") {
                  Some(_) => error_total = error_total + 1
                  None => ()
                }
              _ => ()
            }
          None => ()
        }
        match map.get("input") {
          Some(input) =>
            match input {
              Object(fields) =>
                match fields.get("stdin") {
                  Some(stdin) =>
                    match stdin {
                      String(text) =>
                        if !text.trim().is_empty() {
                          has_stdin = true
                        }
                      _ => ()
                    }
                  None => ()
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
  // 覆盖率由调用方用 diff 结果反推（见 not_proven_from），此处只给结构统计
  Coverage(error_total, has_stdin, check_files)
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
  if !coverage.has_stdin() {
    dimensions.push("stdin")
  }
  let surfaces : Array[String] = []
  if !coverage.checks_files() {
    surfaces.push("files")
  }
  NotProven::new(covered, total, dimensions, surfaces, fuzz_ran)
}

///|
/// 新输入探测的汇总（VR-26 ④）：是否跑过、跑了多少、发现多少不一致
pub struct FuzzSummary(Bool, Int32, Int32)

///|
pub fn FuzzSummary::new(
  ran : Bool,
  cases : Int32,
  mismatches : Int32,
) -> FuzzSummary {
  FuzzSummary(ran, cases, mismatches)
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
pub fn FuzzSummary::none() -> FuzzSummary {
  FuzzSummary(false, 0, 0)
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
/// 覆盖/置信度的机器可读形态（cli-surface.md CS-07…CS-09）
pub fn coverage_json(coverage : Coverage, fuzz : FuzzSummary) -> Json {
  let root : Map[String, Json] = Map([])
  let total = coverage.error_total()
  let covered = if total == 0 { 0 } else { total }
  let branches : Map[String, Json] = Map([])
  branches["covered"] = Json::number(covered.to_double())
  branches["total"] = Json::number(total.to_double())
  root["error_branches"] = Json::object(branches)
  let dimensions : Array[Json] = []
  if !coverage.has_stdin() {
    dimensions.push(Json::string("stdin"))
  }
  root["dimensions_uncovered"] = Json::array(dimensions)
  let surfaces : Array[Json] = []
  if !coverage.checks_files() {
    surfaces.push(Json::string("files"))
  }
  root["surfaces_unchecked"] = Json::array(surfaces)
  let fuzz_obj : Map[String, Json] = Map([])
  fuzz_obj["ran"] = Json::boolean(fuzz.ran())
  fuzz_obj["cases"] = Json::number(fuzz.cases().to_double())
  fuzz_obj["mismatches"] = Json::number(fuzz.mismatches().to_double())
  root["fuzz"] = Json::object(fuzz_obj)
  Json::object(root)
}
