///|
fn proj_diffs() -> Array[@model.CaseDiff] {
  let fields : Array[@model.FieldDiff] = [
    @model.FieldDiff::new("$.title", "a", "b"),
  ]
  [
    @model.CaseDiff::new("c0001", @model.BodyField, fields),
    @model.CaseDiff::new("c0002", @model.Exit, []),
  ]
}

///|
test "IO-03 TAP 输出：差异 not ok、not_proven 进 SKIP" {
  let tap = @model.to_tap(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Fail,
    diffs=proj_diffs(),
    not_proven=["新输入探测：未做"],
  )
  assert_true(tap.has_prefix("TAP version 14"))
  assert_true(tap.contains("1..3"))
  assert_true(tap.contains("not ok 1 - c0001"))
  assert_true(tap.contains("# SKIP 新输入探测：未做"))
}

///|
test "IO-04 SARIF 输出：ruleId 用 kind，硬失败为 error" {
  let sarif = @model.to_sarif(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Fail,
    diffs=proj_diffs(),
  )
  let text = sarif.stringify()
  assert_true(text.contains("2.1.0"))
  let parsed = @json.parse(text.clamped_view())
  match parsed {
    Object(root) =>
      match root.get("runs") {
        Some(Array(runs)) => assert_eq(runs.length(), 1)
        _ => assert_true(false)
      }
    _ => assert_true(false)
  }
  assert_true(text.contains("body-field"))
  assert_true(text.contains("error"))
}

///|
test "JUnit 的 warnings 进入 system-out" {
  let fields : Array[@model.FieldDiff] = []
  let diffs : Array[@model.CaseDiff] = [
    @model.CaseDiff::new("c0001", @model.SuspectedHardcode, fields),
  ]
  let xml = @model.to_junit(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Fail,
    diffs~,
    not_proven=[],
    warnings=["suspected-hardcode: 3 literals"],
  )
  assert_true(xml.contains("<system-out>"))
  assert_true(xml.contains("suspected-hardcode"))
}

///|
test "CTRF 投影：summary 与 tests 状态正确" {
  let ctrf = @model.to_ctrf(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Fail,
    diffs=proj_diffs(),
    not_proven=["新输入探测：未做"],
  )
  let text = ctrf.stringify()
  let parsed = @json.parse(text.clamped_view())
  match parsed {
    Object(root) =>
      match root.get("results") {
        Some(Object(results)) => {
          match results.get("summary") {
            Some(Object(summary)) =>
              match summary.get("tests") {
                Some(value) => assert_eq(value.stringify(), "3")
                _ => assert_true(false)
              }
            _ => assert_true(false)
          }
          match results.get("tests") {
            Some(Array(items)) => assert_eq(items.length(), 3)
            _ => assert_true(false)
          }
        }
        _ => assert_true(false)
      }
    _ => assert_true(false)
  }
  assert_true(text.contains("skipped"))
  assert_true(text.contains("failed"))
}

///|
test "CTRF 在 pass 且无差异时产出一条 passed，tests 不为 0" {
  let empty : Array[@model.CaseDiff] = []
  let ctrf = @model.to_ctrf(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Pass,
    diffs=empty,
    not_proven=[],
  )
  let text = ctrf.stringify()
  assert_true(text.contains("passed"))
  let parsed = @json.parse(text.clamped_view())
  match parsed {
    Object(root) =>
      match root.get("results") {
        Some(Object(results)) =>
          match results.get("summary") {
            Some(Object(summary)) =>
              match summary.get("tests") {
                Some(value) => assert_eq(value.stringify(), "1")
                _ => assert_true(false)
              }
            _ => assert_true(false)
          }
        _ => assert_true(false)
      }
    _ => assert_true(false)
  }
}

///|
test "TAP 的 SKIP 行含换行时必须压成一行" {
  let sep = match (10).to_char() {
    Some(ch) => ch
    None => ' '
  }
  let multi = String::from_array(['第', sep, '二'])
  let sep_text = String::from_array([sep])
  let tap = @model.to_tap(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Pass,
    diffs=[],
    not_proven=[multi],
  )
  let lines = tap.split(sep_text)
  let mut skip_lines = 0
  for line in lines {
    let text = line.to_owned()
    if text.contains("# SKIP") {
      skip_lines = skip_lines + 1
      assert_true(text.contains("第 二"))
    }
  }
  assert_eq(skip_lines, 1)
}

///|
test "CTRF 在 fail 且空差异时不得注入 passed 用例" {
  let empty : Array[@model.CaseDiff] = []
  let reasons : Array[String] = []
  let ctrf = @model.to_ctrf(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Fail,
    diffs=empty,
    not_proven=reasons,
  )
  let parsed = @json.parse(ctrf.stringify().clamped_view())
  match parsed {
    Object(root) =>
      match root.get("results") {
        Some(Object(results)) =>
          match results.get("tests") {
            Some(Array(items)) => assert_eq(items.length(), 0)
            _ => assert_true(false)
          }
        _ => assert_true(false)
      }
    _ => assert_true(false)
  }
}

///|
test "TAP 诊断块的字段含换行时也必须压行" {
  let sep = match (10).to_char() {
    Some(ch) => ch
    None => ' '
  }
  let sep_text = String::from_array([sep])
  let fields : Array[@model.FieldDiff] = [
    @model.FieldDiff::new("$.a", String::from_array(['x', sep, 'y']), "z"),
  ]
  let diffs : Array[@model.CaseDiff] = [
    @model.CaseDiff::new("c0001", @model.Stdout, fields),
  ]
  let tap = @model.to_tap(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Fail,
    diffs~,
    not_proven=[],
  )
  let mut diag_lines = 0
  for line in tap.split(sep_text) {
    if line.to_owned().contains("expected:") {
      diag_lines = diag_lines + 1
      assert_true(line.to_owned().contains("x y"))
    }
  }
  assert_eq(diag_lines, 1)
}
