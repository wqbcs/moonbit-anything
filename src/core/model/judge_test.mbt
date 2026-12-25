///|
fn diff_of(case_id : String, kind : @model.DiffKind) -> @model.CaseDiff {
  let empty : Array[@model.FieldDiff] = []
  @model.CaseDiff::new(case_id, kind, empty)
}

///|
fn exemption_of(
  case_id : String,
  kind : @model.DiffKind,
) -> @model.Exemption raise @model.EngineError {
  @model.Exemption::new(case_id, kind, "已复核", "reviewer")
}

///|
test "judge 豁免后无剩余差异则 pass" {
  let outcome = @model.judge(
    [diff_of("c0001", @model.Stdout)],
    [exemption_of("c0001", @model.Stdout)],
    1,
    true,
    true,
    true,
  ) catch {
    _ => @model.JudgeOutcome::new(@model.Verdict::Error, [], false)
  }
  assert_eq(outcome.verdict().to_string(), "pass")
  assert_eq(outcome.remaining().length(), 0)
}

///|
test "judge 硬失败即使有豁免也 fail" {
  let outcome = @model.judge(
    [diff_of("c0002", @model.Exit)],
    [exemption_of("c0002", @model.Exit)],
    1,
    true,
    true,
    true,
  ) catch {
    _ => @model.JudgeOutcome::new(@model.Verdict::Pass, [], false)
  }
  assert_eq(outcome.verdict().to_string(), "fail")
  assert_eq(outcome.remaining().length(), 1)
}

///|
test "judge 构建失败覆盖豁免结果" {
  let outcome = @model.judge(
    [diff_of("c0001", @model.Stdout)],
    [exemption_of("c0001", @model.Stdout)],
    1,
    false,
    true,
    true,
  ) catch {
    _ => @model.JudgeOutcome::new(@model.Verdict::Pass, [], false)
  }
  assert_eq(outcome.verdict().to_string(), "fail")
}

///|
test "judge 格式失败判 error" {
  let outcome = @model.judge([], [], 0, true, true, false) catch {
    _ => @model.JudgeOutcome::new(@model.Verdict::Pass, [], false)
  }
  assert_eq(outcome.verdict().to_string(), "error")
}

///|
test "judge 豁免计数不一致必须报错" {
  let status = try {
    let _ = @model.judge(
      [diff_of("c0001", @model.Stdout)],
      [exemption_of("c0001", @model.Stdout)],
      2,
      true,
      true,
      true,
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}
