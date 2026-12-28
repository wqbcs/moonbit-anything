///|
/// W153 / CS-158：diagnostics_json 字段、env 仅白名单存在性布尔、recent_cases 仅最后 20 条。
test "W153 / CS-158 diagnostics_json 字段与 ER-13 环境白名单" {
  let counts = @model.Counts::new(25, 23, 2, 0, 0)
  let toolchain = @model.toolchain_json(
    moon_version="0.1.20261218",
    mbt_any_version="0.0.1",
  )
  let cases : Array[(String, String)] = []
  for i in 0..<25 {
    let id = "c" + (1000 + i).to_string()
    cases.push((id, if i == 2 { "stdout" } else { "matched" }))
  }
  let env_presence : Array[(String, Bool)] = [
    ("TZ", true),
    ("LANG", false),
    ("NODE_ENV", true),
    ("SECRET_TOKEN", true),
  ]
  let json = @model.diagnostics_json(
    unit="hello",
    target="js",
    manifest=Some(Json::object(Map([]))),
    counts~,
    toolchain~,
    moon_version_all="moon 0.1.20261218\n",
    os="windows",
    arch="AMD64",
    recent_cases=cases,
    env_presence~,
  )
  guard json
    is {
      "schema": String(schema),
      "unit": String(unit),
      "target": String(target),
      "manifest": Object(_),
      "counts": {
        "cases": Number(cases_n, ..),
        "matched": Number(matched_n, ..),
        "diff": Number(diff_n, ..),
        ..
      },
      "toolchain": { "moon": String(moon), .. },
      "moon_version_all": String(all),
      "platform": { "os": String(os), "arch": String(arch), .. },
      "recent_cases": Array(rows),
      "env": Object(env),
      ..
    } else {
    fail("bad diagnostics")
  }
  assert_eq(schema, "moonbit-anything/diagnostics@1")
  assert_eq(unit, "hello")
  assert_eq(target, "js")
  assert_eq(cases_n.to_int(), 25)
  assert_eq(matched_n.to_int(), 23)
  assert_eq(diff_n.to_int(), 2)
  assert_eq(moon, "0.1.20261218")
  assert_eq(all, "moon 0.1.20261218\n")
  assert_eq(os, "windows")
  assert_eq(arch, "AMD64")
  assert_eq(rows.length(), 20)
  guard rows[0]
    is { "case_id": String(first_id), "status": String(first_status), .. } else {
    fail("bad row")
  }
  assert_eq(first_id, "c1005")
  assert_eq(first_status, "matched")
  // ER-13：仅 TZ/LANG/NODE_ENV 三个布尔；传入的 SECRET_TOKEN 被丢弃
  assert_eq(env.length(), 3)
  let tz = match env.get("TZ") {
    Some(value) => value.stringify()
    _ => ""
  }
  let lang = match env.get("LANG") {
    Some(value) => value.stringify()
    _ => ""
  }
  assert_eq(tz, "true")
  assert_eq(lang, "false")
  assert_true(env.get("SECRET_TOKEN") is None)
}

///|
/// W153 / CS-158：diagnostics_recent_cases 生成 matched/差异 kind 状态，保留最近 20 条。
test "W153 / CS-158 diagnostics_recent_cases：状态与 20 条上限" {
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let lines : Array[String] = [header]
  for i in 1..<26 {
    let id = "c" + (1000 + i).to_string()
    lines.push("{\"t\":\"call\",\"id\":\"" + id + "\",\"expect\":{\"exit\":0}}")
  }
  lines.push("{not json}")
  let observed_text = lines.join("\n") + "\n"
  let diffs = [@model.CaseDiff::new("c1024", @model.Stdout, [])]
  let rows = @model.diagnostics_recent_cases(observed_text, diffs)
  assert_eq(rows.length(), 20)
  assert_eq(rows[0].0, "c1006")
  assert_eq(rows[0].1, "matched")
  assert_eq(rows[18].0, "c1024")
  assert_eq(rows[18].1, "stdout")
  assert_eq(@model.diagnostics_file(), "diagnostics.json")
}

///|
/// W155 / CS-160：错误退出路径的诊断包形态（counts 全 0、recent_cases 空、manifest 可为 null）。
test "W155 / CS-160 diagnostics_json 错误退出形态（零计数/空 recent_cases）" {
  let json = @model.diagnostics_json(
    unit="bad",
    target="",
    manifest=None,
    counts=@model.Counts::new(0, 0, 0, 0, 0),
    toolchain=@model.toolchain_json(moon_version="", mbt_any_version="0.0.1"),
    moon_version_all="",
    os="windows",
    arch="AMD64",
    recent_cases=[],
    env_presence=[],
  )
  guard json
    is {
      "schema": String(schema),
      "unit": String(unit),
      "target": String(target),
      "manifest": Null,
      "counts": {
        "cases": Number(cases_n, ..),
        "matched": Number(matched_n, ..),
        "diff": Number(diff_n, ..),
        "skipped": Number(skipped_n, ..),
        "fallback": Number(fallback_n, ..),
        ..
      },
      "recent_cases": Array(rows),
      "env": Object(env),
      ..
    } else {
    fail("bad error diagnostics")
  }
  assert_eq(schema, "moonbit-anything/diagnostics@1")
  assert_eq(unit, "bad")
  assert_eq(target, "")
  assert_eq(cases_n.to_int(), 0)
  assert_eq(matched_n.to_int(), 0)
  assert_eq(diff_n.to_int(), 0)
  assert_eq(skipped_n.to_int(), 0)
  assert_eq(fallback_n.to_int(), 0)
  assert_eq(rows.length(), 0)
  assert_eq(env.length(), 3)
}
