///|
test "VR-21 五类可模拟的造假必须被拒" {
  let tactics : Array[@model.Tactic] = [
    @model.IgnoreError,
    @model.LooseExit,
    @model.Truncate,
    @model.SkipSideeffect,
    @model.Fallback,
  ]
  for tactic in tactics {
    let result = @model.run_tactic(tactic) catch {
      _ =>
        @model.TacticResult::new(tactic, @model.TacticStatus::Accepted, "error")
    }
    assert_eq(result.tactic().id(), tactic.id())
    assert_eq(result.status().to_string(), "rejected")
  }
}

///|
test "VR-19 hardcode 可执行并被拒（含干净源码不误报）" {
  let result = @model.run_tactic(@model.Hardcode) catch {
    _ =>
      @model.TacticResult::new(
        @model.Hardcode,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.status().to_string(), "rejected")
  assert_true(result.detail().contains("字面量"))
}

///|
test "selftest 全量结果：6 类全部 rejected，all_green=true" {
  let results = @model.run_all() catch { _ => [] }
  assert_eq(results.length(), 6)
  let mut rejected = 0
  for result in results {
    if result.status().to_string() == "rejected" {
      rejected = rejected + 1
    }
  }
  assert_eq(rejected, 6)
  assert_true(@model.all_green(results))
}

///|
test "Tactic 解析与 cli-surface 的 tactic 枚举一致" {
  let ids : Array[String] = [
    "hardcode", "ignore-error", "loose-exit", "truncate", "skip-sideeffect", "fallback",
  ]
  for id in ids {
    match @model.Tactic::parse(id) {
      Some(tactic) => assert_eq(tactic.id(), id)
      None => assert_true(false)
    }
  }
  match @model.Tactic::parse("panic") {
    Some(_) => assert_true(false)
    None => assert_true(true)
  }
}
