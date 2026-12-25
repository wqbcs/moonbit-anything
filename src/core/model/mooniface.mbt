///|
/// 构建结果：字段顺序 ok, first_error
pub struct BuildOutcome(Bool, String)

///|
pub fn BuildOutcome::new(ok : Bool, first_error : String) -> BuildOutcome {
  BuildOutcome(ok, first_error)
}

///|
pub fn BuildOutcome::ok(self : BuildOutcome) -> Bool {
  self.0
}

///|
pub fn BuildOutcome::first_error(self : BuildOutcome) -> String {
  self.1
}

///|
/// 测试结果：字段顺序 total, passed, failed
pub struct TestOutcome(Int32, Int32, Int32)

///|
pub fn TestOutcome::new(
  total : Int32,
  passed : Int32,
  failed : Int32,
) -> TestOutcome {
  TestOutcome(total, passed, failed)
}

///|
pub fn TestOutcome::total(self : TestOutcome) -> Int32 {
  self.0
}

///|
pub fn TestOutcome::passed(self : TestOutcome) -> Int32 {
  self.1
}

///|
pub fn TestOutcome::failed(self : TestOutcome) -> Int32 {
  self.2
}

///|
/// 测试是否通过：必须真的跑过用例（total > 0）且无失败。
/// 只解析输出文本，不执行任何命令（`mooniface` 的 IO 部分留给 CLI/平台层）。
pub fn TestOutcome::ok(self : TestOutcome) -> Bool {
  // 必须真跑过、无失败，且 passed+failed 与 total 自洽（防止解析出畸形数字）
  self.0 > 0 && self.2 == 0 && self.1 + self.2 == self.0
}

///|
fn first_error_line(text : String) -> String {
  for raw in text.split("\n") {
    let line = raw.to_owned()
    let trimmed : String = line.trim().to_owned()
    if trimmed.has_prefix("Error:") || trimmed.has_prefix("error:") {
      return trimmed
    }
    if trimmed.contains("Failed with") {
      return trimmed
    }
  }
  ""
}

///|
/// 解析 `moon build` 的输出（人读文本）。
/// 成功判据：出现 "Finished." 或 "now up to date"，且没有 "Failed"/"Error:"。
/// 失败时 `first_error` 取首条错误行；取不到则返回 "unknown build failure"。
pub fn parse_build_output(text : String) -> BuildOutcome {
  let has_failure = text.contains("Failed with") ||
    text.contains("Error:") ||
    text.contains("error:") ||
    text.contains("failed to run build")
  if has_failure {
    let line = first_error_line(text)
    BuildOutcome::new(
      false,
      if line.is_empty() {
        "unknown build failure"
      } else {
        line
      },
    )
  } else if text.contains("Finished.") || text.contains("now up to date") {
    BuildOutcome::new(true, "")
  } else {
    BuildOutcome::new(false, "unknown build output")
  }
}

///|
fn last_int_after(text : String, marker : String) -> Int32 {
  let mut result = 0
  let mut rest = text
  let mut searching = true
  while searching {
    match rest.find(marker) {
      Some(position) => {
        let after = position + marker.length()
        let tail = rest[after:].to_owned()
        // 取前导数字
        let mut digits = ""
        let mut i = 0
        while i < tail.length() {
          match tail.get_char(i) {
            Some(ch) =>
              if ch.is_ascii_digit() {
                digits = digits + tail[i:i + 1].to_owned()
                i = i + 1
                continue
              }
            None => ()
          }
          break
        }
        if digits.length() > 0 {
          result = @string.parse_int(digits) catch { _ => result }
        }
        rest = tail
      }
      None => searching = false
    }
  }
  result
}

///|
/// 解析 `moon test` 的汇总行：`Total tests: N, passed: M, failed: K.`
/// 找不到汇总行时返回全 0（`ok()` 为 false，避免"没跑测试却算通过"）。
pub fn parse_test_output(text : String) -> TestOutcome {
  // 多包工程会输出多行汇总：必须累加，不能取最后一条（否则前端包的失败会被吞掉）
  let mut total = 0
  let mut passed = 0
  let mut failed = 0
  for raw in text.split(nl()) {
    let line = raw.to_owned()
    if line.contains("Total tests:") {
      total = total + last_int_after(line, "Total tests: ")
      passed = passed + last_int_after(line, "passed: ")
      failed = failed + last_int_after(line, "failed: ")
    }
  }
  TestOutcome::new(total, passed, failed)
}
