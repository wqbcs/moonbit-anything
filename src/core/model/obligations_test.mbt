///|
fn obligation_sample_lines() -> Array[String] {
  [
    "{\"id\":\"c0000\",\"target\":\"js\"}", "{\"id\":\"c0001\",\"t\":\"call\",\"input\":{\"argv\":[\"a\"]},\"expect\":{\"exit\":0,\"stdout\":\"ok\",\"error\":\"TypeError\",\"files\":{\"a.txt\":\"x\"}}}",
    "{\"id\":\"c0002\",\"t\":\"call\",\"input\":{\"stdin\":\"in\"},\"expect\":{\"exit\":1,\"stderr\":\"bad\"}}",
  ]
}

///|
fn obligation_status_of(
  report : @model.ObligationsReport,
  id : String,
) -> String {
  match report.json() {
    Object(root) =>
      match root.get("obligations") {
        Some(Array(items)) =>
          for item in items {
            match item {
              Object(fields) =>
                match fields.get("id") {
                  Some(String(text)) if text == id =>
                    match fields.get("status") {
                      Some(String(status)) => return status
                      _ => ()
                    }
                  _ => ()
                }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  "<missing>"
}

///|
test "CS-192 build_obligations_report 从证据推导 proven/unproven 与证据回指" {
  let lines = obligation_sample_lines()
  let analysis = @model.analyze_coverage(lines, false, [], observed=true)
  let report = @model.build_obligations_report(
    unit="demo",
    target="js",
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=true,
    fuzz=@model.FuzzSummary::none(),
    contract_signed=false,
  )
  assert_eq(report.proven(), 8)
  assert_eq(report.unproven(), 4)
  assert_eq(report.excluded(), 0)
  assert_eq(report.lines().length(), 12)
  assert_eq(obligation_status_of(report, "observed"), "proven")
  assert_eq(obligation_status_of(report, "error-branches"), "proven")
  assert_eq(obligation_status_of(report, "dimension:argv"), "proven")
  assert_eq(obligation_status_of(report, "dimension:stdin"), "proven")
  assert_eq(obligation_status_of(report, "dimension:env"), "unproven")
  assert_eq(obligation_status_of(report, "surface:files"), "proven")
  assert_eq(obligation_status_of(report, "surface:http"), "unproven")
  assert_eq(obligation_status_of(report, "new-input"), "unproven")
  assert_eq(obligation_status_of(report, "contract"), "unproven")
  // JSON 顶层字段与证据回指
  match report.json() {
    Object(root) => {
      match root.get("schema") {
        Some(String(text)) => assert_eq(text, "moonbit-anything/obligations@1")
        _ => assert_true(false)
      }
      match root.get("unit") {
        Some(String(text)) => assert_eq(text, "demo")
        _ => assert_true(false)
      }
      match root.get("target") {
        Some(String(text)) => assert_eq(text, "js")
        _ => assert_true(false)
      }
    }
    _ => assert_true(false)
  }
  assert_true(report.json().stringify().contains("\"observed\":true"))
  let joined = report.lines().join("\n")
  assert_true(
    joined.contains(
      "proven error-branches (error-branch): covered=1/1 case=c0001",
    ),
  )
  assert_true(
    joined.contains(
      "proven dimension:stdin (dimension): covered=1/2 case=c0002",
    ),
  )
}

///|
test "CS-192 build_obligations_report 无动作/无观测/fuzz 不一致时不得给 proven" {
  let header_only : Array[String] = ["{\"id\":\"c0000\",\"target\":\"js\"}"]
  let analysis = @model.analyze_coverage(header_only, false, [], observed=false)
  let report = @model.build_obligations_report(
    unit="empty",
    target="native",
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=false,
    fuzz=@model.FuzzSummary::new(true, 4, 2, target="native"),
    contract_signed=true,
  )
  assert_eq(report.excluded(), 4)
  assert_eq(report.proven(), 1)
  assert_eq(report.unproven(), 7)
  assert_eq(obligation_status_of(report, "observed"), "unproven")
  assert_eq(obligation_status_of(report, "error-branches"), "excluded")
  assert_eq(obligation_status_of(report, "dimension:argv"), "excluded")
  assert_eq(obligation_status_of(report, "surface:http"), "unproven")
  assert_eq(obligation_status_of(report, "new-input"), "unproven")
  assert_eq(obligation_status_of(report, "contract"), "proven")
  let ok_fuzz = @model.build_obligations_report(
    unit="empty",
    target="native",
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=false,
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="native"),
    contract_signed=true,
  )
  assert_eq(obligation_status_of(ok_fuzz, "new-input"), "proven")
  assert_eq(
    @model.obligations_summary_line(
      unit="empty",
      target="native",
      proven=ok_fuzz.proven(),
      unproven=ok_fuzz.unproven(),
      excluded=ok_fuzz.excluded(),
    ),
    "obligations: unit=empty target=native proven=2 unproven=6 excluded=4",
  )
}

///|
test "W223 / CS-212 build_obligations_report 会话入口义务 session:entries" {
  let lines = obligation_sample_lines()
  let analysis = @model.analyze_coverage(lines, false, [], observed=true)
  let base = @model.build_obligations_report(
    unit="demo",
    target="js",
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=true,
    fuzz=@model.FuzzSummary::none(),
    contract_signed=false,
  )
  assert_eq(obligation_status_of(base, "session:entries"), "<missing>")
  let ok = @model.build_obligations_report(
    unit="demo",
    target="js",
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=true,
    fuzz=@model.FuzzSummary::none(),
    contract_signed=false,
    session_entries=[("web", 1), ("api", 2)],
  )
  assert_eq(obligation_status_of(ok, "session:entries"), "proven")
  assert_eq(ok.proven(), base.proven() + 1)
  let bad = @model.build_obligations_report(
    unit="demo",
    target="js",
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=true,
    fuzz=@model.FuzzSummary::none(),
    contract_signed=false,
    session_entries=[("web", 1), ("api", 0)],
  )
  assert_eq(obligation_status_of(bad, "session:entries"), "unproven")
  assert_eq(bad.unproven(), base.unproven() + 1)
  let mut found = false
  for line in bad.unproven_lines() {
    if line.contains("session:entries") && line.contains("api") {
      found = true
    }
  }
  assert_true(found)
}
