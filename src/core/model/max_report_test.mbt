///|
test "CS-19 --max-report 默认 50，非法值返回 Usage（退出码 2）" {
  assert_eq(@model.resolve_max_report(None), 50)
  assert_eq(@model.resolve_max_report(Some("3")), 3)
  assert_eq(@model.resolve_max_report(Some(" 7 ")), 7)
  for bad in ["0", "-1", "abc", ""] {
    let status = try {
      let _ = @model.resolve_max_report(Some(bad))
      0
    } catch {
      err => err.exit_code()
    }
    assert_eq(status, 2)
  }
}

///|
test "CS-19 limit_report_diffs 只截断 diffs 并记录 truncated，counts 不变" {
  let report : Json = {
    "schema": "moonbit-anything/report@1",
    "unit": "u",
    "target": "js",
    "verdict": "fail",
    "counts": {
      "cases": 3,
      "matched": 0,
      "diff": 3,
      "skipped": 0,
      "fallback": 0,
    },
    "diffs": [
      { "case_id": "c0001", "kind": "exit" },
      { "case_id": "c0002", "kind": "exit" },
      { "case_id": "c0003", "kind": "exit" },
    ],
  }
  let limited = @model.limit_report_diffs(report, 2)
  guard limited
    is {
      "diffs": Array(diffs),
      "truncated": {
        "shown": Number(shown, ..),
        "total": Number(total, ..),
        ..
      },
      "counts": { "cases": Number(cases, ..), .. },
      ..
    } else {
    fail("expected truncated report shape")
  }
  assert_eq(diffs.length(), 2)
  assert_eq(shown.to_int(), 2)
  assert_eq(total.to_int(), 3)
  assert_eq(cases.to_int(), 3)
  // 未超限时不截断、不添加字段
  let untouched = @model.limit_report_diffs(report, 5)
  assert_false(untouched.stringify().contains("truncated"))
  // 非对象输入原样返回
  assert_eq(@model.limit_report_diffs(Json::string("x"), 1), Json::string("x"))
}
