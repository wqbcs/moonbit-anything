///|
fn make_diff(case_id : String, kind : @model.DiffKind) -> @model.CaseDiff {
  let empty : Array[@model.FieldDiff] = []
  @model.CaseDiff::new(case_id, kind, empty)
}

///|
test "VR-09 豁免命中后从 remaining 移除" {
  let diffs : Array[@model.CaseDiff] = [make_diff("c0001", @model.Stdout)]
  let ex : Array[@model.Exemption] = [
    @model.Exemption::new(
      "c0001",
      @model.Stdout,
      "版本字符串差异",
      "alice",
    ) catch {
      _ =>
        @model.Exemption::new("x", @model.Stdout, "x", "x") catch {
          _ => @model.Exemption::new("", @model.Stdout, "", "")
        }
    },
  ]
  let result = @model.apply_exemptions(diffs, ex, 1) catch {
    _ => @model.ExemptionResult::new([], [], false)
  }
  assert_eq(result.remaining().length(), 0)
  assert_eq(result.exempted().length(), 1)
}

///|
test "VR-14 硬失败不可豁免" {
  let diffs : Array[@model.CaseDiff] = [make_diff("c0002", @model.Exit)]
  let ex : Array[@model.Exemption] = [
    @model.Exemption::new("c0002", @model.Exit, "退出码差异", "bob") catch {
      _ =>
        @model.Exemption::new("x", @model.Stdout, "x", "x") catch {
          _ => @model.Exemption::new("", @model.Stdout, "", "")
        }
    },
  ]
  let result = @model.apply_exemptions(diffs, ex, 1) catch {
    _ => @model.ExemptionResult::new([], [], false)
  }
  assert_eq(result.remaining().length(), 1)
  assert_eq(result.exempted().length(), 0)
}

///|
test "VR-10 计数不一致必须报错" {
  let diffs : Array[@model.CaseDiff] = []
  let ex : Array[@model.Exemption] = []
  let status = try {
    let _ = @model.apply_exemptions(diffs, ex, 1)
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "VR-11 缺 reviewer 的豁免必须被拒" {
  let status = try {
    let _ = @model.Exemption::new("c0001", @model.Stdout, "理由", "  ")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 4)
}

///|
test "VR-12 豁免比例超过 20% 触发告警" {
  let diffs : Array[@model.CaseDiff] = [
    make_diff("c0001", @model.Stdout),
    make_diff("c0002", @model.Stdout),
    make_diff("c0003", @model.Stdout),
  ]
  let e1 = @model.Exemption::new("c0001", @model.Stdout, "r", "alice") catch {
    _ => @model.Exemption::new("", @model.Stdout, "", "")
  }
  let result = @model.apply_exemptions(diffs, [e1], 1) catch {
    _ => @model.ExemptionResult::new([], [], false)
  }
  // 1/3 ≈ 33% > 20%
  assert_true(result.ratio_warning())
}
