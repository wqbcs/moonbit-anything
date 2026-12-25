///|
/// TAP 14 投影（docs/06-ecosystem/interop-and-formats.md IO-03/IO-05）。
/// 差异用例输出 `not ok`，`not_proven` 输出 `ok ... # SKIP`（不得丢弃）。
pub fn to_tap(
  unit~ : String,
  target~ : String,
  verdict~ : Verdict,
  diffs~ : Array[CaseDiff],
  not_proven~ : Array[String],
) -> String {
  let total = diffs.length() + not_proven.length()
  let mut out = "TAP version 14" + nl()
  out = out + "1.." + total.to_string() + nl()
  let mut index = 1
  for diff in diffs {
    out = out +
      "not ok " +
      index.to_string() +
      " - " +
      one_line(diff.case_id()) +
      nl()
    out = out + "  ---" + nl()
    out = out + "  kind: " + diff.kind().to_string() + nl()
    for field in diff.fields() {
      out = out + "  path: " + one_line(field.path()) + nl()
      out = out + "  expected: " + one_line(field.expected()) + nl()
      out = out + "  actual: " + one_line(field.actual()) + nl()
    }
    out = out + "  unit: " + unit + nl()
    out = out + "  target: " + target + nl()
    out = out + "  verdict: " + verdict.to_string() + nl()
    out = out + "  ..." + nl()
    index = index + 1
  }
  for item in not_proven {
    out = out +
      "ok " +
      index.to_string() +
      " - not-proven # SKIP " +
      one_line(item) +
      nl()
    index = index + 1
  }
  out
}

///|
fn sarif_level(kind : DiffKind) -> String {
  if kind.is_hard_failure() {
    "error"
  } else {
    "warning"
  }
}

///|
/// SARIF 2.1.0 投影（IO-04：`ruleId` 用差异 `kind`，硬失败为 error，其余 warning）。
pub fn to_sarif(
  unit~ : String,
  target~ : String,
  verdict~ : Verdict,
  diffs~ : Array[CaseDiff],
) -> Json {
  let results : Array[Json] = []
  for diff in diffs {
    let result : Map[String, Json] = Map([])
    result["ruleId"] = Json::string(diff.kind().to_string())
    result["level"] = Json::string(sarif_level(diff.kind()))
    let message : Map[String, Json] = Map([])
    message["text"] = Json::string(
      "case " +
      diff.case_id() +
      ": " +
      diff.kind().to_string() +
      " " +
      field_summary(diff.fields()),
    )
    result["message"] = Json::object(message)
    results.push(Json::object(result))
  }
  let driver : Map[String, Json] = Map([])
  driver["name"] = Json::string("moonbit-anything")
  driver["informationUri"] = Json::string("https://github.com/moonbit-anything")
  let tool : Map[String, Json] = Map([])
  tool["driver"] = Json::object(driver)
  let run : Map[String, Json] = Map([])
  run["tool"] = Json::object(tool)
  run["results"] = Json::array(results)
  let properties : Map[String, Json] = Map([])
  properties["unit"] = Json::string(unit)
  properties["target"] = Json::string(target)
  properties["verdict"] = Json::string(verdict.to_string())
  run["properties"] = Json::object(properties)
  let root : Map[String, Json] = Map([])
  root["version"] = Json::string("2.1.0")
  root["$schema"] = Json::string(
    "https://json.schemastore.org/sarif-2.1.0.json",
  )
  root["runs"] = Json::array([Json::object(run)])
  Json::object(root)
}

///|
/// CTRF 投影（docs/06-ecosystem/interop-and-formats.md：与 moontest 的报告生态对齐）。
/// 每个差异条目一个 `failed` 用例；`not_proven` 一个 `skipped` 用例（不得丢弃）。
pub fn to_ctrf(
  unit~ : String,
  target~ : String,
  verdict~ : Verdict,
  diffs~ : Array[CaseDiff],
  not_proven~ : Array[String],
) -> Json {
  let tests : Array[Json] = []
  for diff in diffs {
    let item : Map[String, Json] = Map([])
    item["name"] = Json::string(diff.case_id())
    item["status"] = Json::string("failed")
    item["duration"] = Json::number(0.0)
    item["message"] = Json::string(
      diff.kind().to_string() + ": " + field_summary(diff.fields()),
    )
    tests.push(Json::object(item))
  }
  // pass 且没有任何差异/未证明项时，仍要产出一条 passed，避免消费方看到 tests=0
  if verdict.to_string() == "pass" &&
    diffs.length() == 0 &&
    not_proven.length() == 0 {
    let ok_item : Map[String, Json] = Map([])
    ok_item["name"] = Json::string(unit + " (" + target + ")")
    ok_item["status"] = Json::string("passed")
    ok_item["duration"] = Json::number(0.0)
    ok_item["message"] = Json::string("verdict=pass")
    tests.push(Json::object(ok_item))
  }
  for reason in not_proven {
    let item : Map[String, Json] = Map([])
    item["name"] = Json::string("not-proven")
    item["status"] = Json::string("skipped")
    item["duration"] = Json::number(0.0)
    item["message"] = Json::string(reason)
    tests.push(Json::object(item))
  }
  let summary : Map[String, Json] = Map([])
  summary["tests"] = Json::number(tests.length().to_double())
  summary["failed"] = Json::number(diffs.length().to_double())
  summary["skipped"] = Json::number(not_proven.length().to_double())
  let passed = if diffs.length() == 0 && not_proven.length() == 0 {
    1.0
  } else {
    0.0
  }
  summary["passed"] = Json::number(passed)
  summary["pending"] = Json::number(0.0)
  summary["other"] = Json::number(0.0)
  let tool : Map[String, Json] = Map([])
  tool["name"] = Json::string("moonbit-anything")
  let results : Map[String, Json] = Map([])
  results["tool"] = Json::object(tool)
  results["summary"] = Json::object(summary)
  results["tests"] = Json::array(tests)
  let root : Map[String, Json] = Map([])
  root["results"] = Json::object(results)
  let extra : Map[String, Json] = Map([])
  extra["unit"] = Json::string(unit)
  extra["target"] = Json::string(target)
  extra["verdict"] = Json::string(verdict.to_string())
  root["extra"] = Json::object(extra)
  Json::object(root)
}
