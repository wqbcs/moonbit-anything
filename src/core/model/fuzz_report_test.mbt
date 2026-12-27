///|
test "CS-29 fuzz 报告生成与解析往返" {
  let text = @model.fuzz_report_json(
    unit="fuzz",
    target="js",
    cases=4,
    mismatches=2,
  )
  assert_true(text.contains("\"schema\":\"moonbit-anything/fuzz@1\""))
  assert_true(text.contains("\"status\":\"mismatches\""))
  let summary = @model.parse_fuzz_report(text, unit="fuzz")
  assert_true(summary.ran())
  assert_eq(summary.cases(), 4)
  assert_eq(summary.mismatches(), 2)
  let passed = @model.fuzz_report_json(
    unit="fuzz",
    target="js",
    cases=3,
    mismatches=0,
  )
  assert_eq(@model.fuzz_status(0), "passed")
  let ok = @model.parse_fuzz_report(passed, unit="fuzz")
  assert_eq(ok.mismatches(), 0)
  // W124 / CS-129：CLI --json 使用同一 fuzz@1 结构的美化输出
  let pretty = @model.fuzz_report_value(
    unit="fuzz",
    target="js",
    cases=4,
    mismatches=2,
  ).stringify(indent=2)
  assert_true(pretty.contains("\"schema\": \"moonbit-anything/fuzz@1\""))
  let pretty_summary = @model.parse_fuzz_report(pretty, unit="fuzz")
  assert_eq(pretty_summary.cases(), 4)
  assert_eq(pretty_summary.mismatches(), 2)
}

///|
test "CS-29 fuzz 报告校验拒绝：status 不一致/负数/unit 不一致/非 JSON" {
  let parse_code = fn(text : String, unit : String) -> Int32 {
    let code = try {
      ignore(@model.parse_fuzz_report(text, unit~))
      0
    } catch {
      err => err.exit_code()
    }
    code
  }
  let bad_status = "{\"schema\":\"moonbit-anything/fuzz@1\",\"unit\":\"u\",\"target\":\"js\",\"cases\":1,\"mismatches\":0,\"status\":\"mismatches\"}"
  assert_eq(parse_code(bad_status, "u"), 4)
  let negative = "{\"schema\":\"moonbit-anything/fuzz@1\",\"unit\":\"u\",\"target\":\"js\",\"cases\":-1,\"mismatches\":0,\"status\":\"passed\"}"
  assert_eq(parse_code(negative, "u"), 4)
  let good = @model.fuzz_report_json(
    unit="u",
    target="js",
    cases=1,
    mismatches=0,
  )
  assert_eq(parse_code(good, "other"), 4)
  assert_eq(parse_code("not json", "u"), 4)
  assert_eq(parse_code(good, "u"), 0)
}

///|
test "CS-29 load_fuzz_summary：缺失 → none；存在 → ran；非法 → InvalidFormat" {
  let missing : Map[String, String] = Map([])
  let fs_missing = @model.FileSystem::memory(missing)
  let none = @model.load_fuzz_summary(fs_missing, "u", "u") catch {
    _ => fail("load_fuzz_summary failed")
  }
  assert_true(!none.ran())
  let files : Map[String, String] = Map([])
  files["u/fuzz.json"] = @model.fuzz_report_json(
    unit="u",
    target="js",
    cases=6,
    mismatches=1,
  )
  let fs_ok = @model.FileSystem::memory(files)
  let summary = @model.load_fuzz_summary(fs_ok, "u", "u") catch {
    _ => fail("load_fuzz_summary failed")
  }
  assert_true(summary.ran())
  assert_eq(summary.cases(), 6)
  assert_eq(summary.mismatches(), 1)
  assert_eq(summary.target(), "js")
  // W20：fuzz 证据只作用于同 target；跨 target 视为未跑
  assert_true(summary.for_target("js").ran())
  assert_true(!summary.for_target("native").ran())
  assert_eq(summary.for_target("native").mismatches(), 0)
  // target 未指定的构造（兼容旧调用）可作用于任意 target
  let unspecified = @model.FuzzSummary::new(true, 3, 0)
  assert_true(unspecified.for_target("native").ran())
  let bad_files : Map[String, String] = Map([])
  bad_files["u/fuzz.json"] = "{"
  let fs_bad = @model.FileSystem::memory(bad_files)
  let code = try {
    ignore(@model.load_fuzz_summary(fs_bad, "u", "u"))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
}

///|
test "CS-29 run_unit 消费 fuzz 汇总：mismatches>0 判 fail 且 not_proven 写明" {
  let files : Map[String, String] = Map([])
  files[".mbt-anything/units/hello/manifest.json"] = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"hello\",\"entry\":{\"kind\":\"exec\",\"path\":\"dist/hello.js\"},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20260703\"}}"
  let rec = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}\n{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\"}}\n"
  files[".mbt-anything/units/hello/recording.jsonl"] = rec
  files[".mbt-anything/units/hello/observed.jsonl"] = rec
  let fs = @model.FileSystem::memory(files)
  let evaluation = @model.run_unit(
    fs,
    ".mbt-anything/units/hello",
    "hello",
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    fuzz=@model.FuzzSummary::new(true, 5, 1),
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Pass,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.verdict().to_string(), "fail")
  let joined = evaluation.not_proven().join(" | ")
  assert_true(
    joined.contains("新输入探测：已运行 5 条，发现 1 处不一致"),
  )
}

///|
test "IP-34 / CS-46 fuzz 证据按 target 分文件：目标级优先、legacy 回退与校验" {
  let unit = "u"
  let js_report = "{\"schema\":\"moonbit-anything/fuzz@1\",\"unit\":\"u\",\"target\":\"js\",\"cases\":2,\"mismatches\":0,\"status\":\"passed\"}\n"
  let native_report = "{\"schema\":\"moonbit-anything/fuzz@1\",\"unit\":\"u\",\"target\":\"native\",\"cases\":4,\"mismatches\":3,\"status\":\"mismatches\"}\n"
  let files : Map[String, String] = Map([])
  files["d/fuzz.js.json"] = js_report
  files["d/fuzz.native.json"] = native_report
  let fs = @model.FileSystem::memory(files)
  let js = @model.load_fuzz_summary(fs, "d", unit, target="js") catch {
    _ => fail("js load")
  }
  assert_true(js.ran())
  assert_eq(js.cases(), 2)
  assert_eq(js.mismatches(), 0)
  let nat = @model.load_fuzz_summary(fs, "d", unit, target="native") catch {
    _ => fail("native load")
  }
  assert_true(nat.ran())
  assert_eq(nat.mismatches(), 3)
  let bad : Map[String, String] = Map([])
  bad["d/fuzz.js.json"] = native_report
  let bad_fs = @model.FileSystem::memory(bad)
  let code = try {
    ignore(@model.load_fuzz_summary(bad_fs, "d", unit, target="js"))
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
  let legacy : Map[String, String] = Map([])
  legacy["d/fuzz.json"] = js_report
  let legacy_fs = @model.FileSystem::memory(legacy)
  let l_js = @model.load_fuzz_summary(legacy_fs, "d", unit, target="js") catch {
    _ => fail("legacy js")
  }
  assert_true(l_js.ran())
  let l_nat = @model.load_fuzz_summary(legacy_fs, "d", unit, target="native") catch {
    _ => fail("legacy nat")
  }
  assert_false(l_nat.ran())
  let both : Map[String, String] = Map([])
  both["d/fuzz.json"] = js_report
  both["d/fuzz.js.json"] = js_report
  both["d/fuzz.native.json"] = native_report
  let both_fs = @model.FileSystem::memory(both)
  let names = @model.fuzz_evidence_files(both_fs, "d", [
    "native", "js", "wasm-gc",
  ])
  assert_eq(names, ["fuzz.json", "fuzz.native.json", "fuzz.js.json"])
  assert_eq(@model.fuzz_target_file("js"), "fuzz.js.json")
}
