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
test "VR-21 selftest 全量结果：17 类全部 rejected，all_green=true" {
  let results = @model.run_all() catch { _ => [] }
  assert_eq(results.length(), 17)
  let mut rejected = 0
  for result in results {
    if result.status().to_string() == "rejected" {
      rejected = rejected + 1
    }
  }
  assert_eq(rejected, 17)
  assert_true(@model.all_green(results))
  let report = @model.selftest_report_json(results)
  let report_text = report.stringify()
  assert_true(
    report_text.contains("\"schema\":\"moonbit-anything/selftest@1\""),
  )
  assert_true(report_text.contains("\"all_green\":true"))
  assert_true(report_text.contains("\"tactic\":\"loose-http\""))
  assert_true(report_text.contains("\"status\":\"rejected\""))
}

///|
test "W83 / CS-88 loose-http：HTTP 响应头差异必须被拒" {
  let result = @model.run_tactic(@model.LooseHttp) catch {
    _ =>
      @model.TacticResult::new(
        @model.LooseHttp,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.status().to_string(), "rejected")
}

///|
test "VR-21 tamper-record 可执行并被拒（含未篡改不误报）" {
  let result = @model.run_tactic(@model.TamperRecord) catch {
    _ =>
      @model.TacticResult::new(
        @model.TamperRecord,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.status().to_string(), "rejected")
  assert_true(result.detail().contains("契约校验"))
  assert_true(result.detail().contains("changed=1"))
  assert_true(result.detail().contains("missing=2"))
}

///|
test "Tactic 解析与 cli-surface 的 tactic 枚举一致" {
  let ids : Array[String] = [
    "hardcode", "ignore-error", "loose-exit", "truncate", "skip-sideeffect", "fallback",
    "tamper-record", "loose-http", "extra-sideeffect", "swapped-cases", "missing-case",
    "extra-case", "unaccepted-exemption", "tamper-fuzz", "tamper-known-diffs", "cross-target",
    "fake-proven",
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

///|
test "CS-30 run_only 只跑指定手法；未知 tactic → Usage 2" {
  let results = @model.run_only("tamper-record") catch { _ => [] }
  assert_eq(results.length(), 1)
  assert_eq(results[0].tactic().id(), "tamper-record")
  assert_eq(results[0].status().to_string(), "rejected")
  let code = try {
    ignore(@model.run_only("nope"))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 2)
}

///|
test "W97 / CS-102 extra-sideeffect：files 多出未声明文件必须被拒" {
  let result = @model.run_tactic(@model.ExtraSideeffect) catch {
    _ =>
      @model.TacticResult::new(
        @model.ExtraSideeffect,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.status().to_string(), "rejected")
}

///|
test "W101 / CS-106 swapped-cases：两条用例输出互换必须被拒" {
  let result = @model.run_tactic(@model.SwappedCases) catch {
    _ =>
      @model.TacticResult::new(
        @model.SwappedCases,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.status().to_string(), "rejected")
}

///|
/// W114 / CS-119 missing-case：observed 漏掉一条录制用例必须被拒（不得静默当全部匹配）。
test "W114 / CS-119 missing-case：observed 漏掉一条用例必须被拒" {
  let result = @model.run_tactic(@model.MissingCase) catch {
    _ =>
      @model.TacticResult::new(
        @model.MissingCase,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.status().to_string(), "rejected")
}

///|
/// W115 / CS-120 extra-case：observed 多出一条录制未声明的用例必须被拒（不得静默忽略）。
test "W115 / CS-120 extra-case：observed 多出一条用例必须被拒" {
  let result = @model.run_tactic(@model.ExtraCase) catch {
    _ =>
      @model.TacticResult::new(
        @model.ExtraCase,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.status().to_string(), "rejected")
}

///|
/// W129 / CS-134 unaccepted-exemption：known-diffs 豁免掩盖真实差异但未显式接受必须被拒（VR-10）。
test "W129 / CS-134 unaccepted-exemption：未显式接受的豁免必须被拒" {
  let result = @model.run_tactic(@model.UnacceptedExemption) catch {
    _ =>
      @model.TacticResult::new(
        @model.UnacceptedExemption,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.status().to_string(), "rejected")
  assert_true(result.detail().contains("VR-10"))
}

///|
/// W137 / CS-142 tamper-fuzz：伪造 fuzz 证据（status↔mismatches 不一致/负数）必须被拒（CS-29）。
test "W137 / CS-142 tamper-fuzz：伪造 fuzz 证据必须被拒" {
  let result = @model.run_tactic(@model.TamperFuzz) catch {
    _ =>
      @model.TacticResult::new(
        @model.TamperFuzz,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.status().to_string(), "rejected")
  assert_true(result.detail().contains("status"))
}

///|
/// W143 / CS-148 tamper-known-diffs：伪造 known-diffs 豁免条目（缺 reviewer/未知 kind/非法 JSON）必须被拒。
test "W143 / CS-148 tamper-known-diffs：伪造豁免条目必须被拒" {
  let result = @model.run_tactic(@model.TamperKnownDiffs) catch {
    _ =>
      @model.TacticResult::new(
        @model.TamperKnownDiffs,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.status().to_string(), "rejected")
  assert_true(result.detail().contains("reviewer"))
}

///|
/// W151 / CS-156 cross-target：跨 target 比较必须被拒（VR-25），同 target 对照必须 pass。
test "W151 / CS-156 cross-target：跨 target 比较必须被拒" {
  let result = @model.run_tactic(@model.CrossTarget) catch {
    _ =>
      @model.TacticResult::new(
        @model.CrossTarget,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.status().to_string(), "rejected")
  assert_true(result.detail().contains("VR-25"))
}

///|
test "W191 / CS-197 fake-proven：缺契约/构建证据时 prove 不得给 proven" {
  let result = @model.run_tactic(@model.FakeProven) catch {
    _ =>
      @model.TacticResult::new(
        @model.FakeProven,
        @model.TacticStatus::Accepted,
        "error",
      )
  }
  assert_eq(result.tactic().id(), "fake-proven")
  assert_eq(result.status().to_string(), "rejected")
  assert_true(result.detail().contains("contract"))
  assert_true(result.detail().contains("build"))
}
