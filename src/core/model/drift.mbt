///|
/// W24 / CS-40：`drift` 的纯函数层——录制是否仍描述原程序（原程序漂移检测）。
/// 与 `contract`（防篡改）互补：drift 关注上游程序变化，contract 关注录制/契约被改。

///|
/// 按 case 去重的漂移清单（保留首次出现的 diff kind；顺序稳定）。
pub fn drift_case_pairs(diffs : Array[CaseDiff]) -> Array[(String, String)] {
  let seen : Array[String] = []
  let pairs : Array[(String, String)] = []
  for diff in diffs {
    let id = diff.case_id()
    if !seen.contains(id) {
      seen.push(id)
      pairs.push((id, diff.kind().to_string()))
    }
  }
  pairs
}

///|
/// 漂移报告：按 case 去重（保留首次出现的 diff kind）。
/// 返回 `drift@1`：`{schema, unit, target, cases, drifted, drifted_cases:[{case_id, kind}]}`。
pub fn drift_report_json(
  unit~ : String,
  target~ : String,
  cases~ : Int32,
  diffs~ : Array[CaseDiff],
) -> Json {
  let pairs = drift_case_pairs(diffs)
  let items : Array[Json] = []
  for pair in pairs {
    let item : Map[String, Json] = Map([])
    item["case_id"] = Json::string(pair.0)
    item["kind"] = Json::string(pair.1)
    items.push(Json::object(item))
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/drift@1")
  top["unit"] = Json::string(unit)
  top["target"] = Json::string(target)
  top["cases"] = Json::number(cases.to_double())
  top["drifted"] = Json::number(pairs.length().to_double())
  top["drifted_cases"] = Json::array(items)
  Json::object(top)
}

///|
/// 人读摘要行：`drift: unit=<u> target=<t> cases=N drifted=M`。
pub fn drift_summary_line(
  unit~ : String,
  target~ : String,
  cases~ : Int32,
  drifted~ : Int32,
) -> String {
  "drift: unit=" +
  unit +
  " target=" +
  target +
  " cases=" +
  cases.to_string() +
  " drifted=" +
  drifted.to_string()
}
