///|
fn hdr() -> String {
  "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
}

///|
fn no_exempt() -> Array[@model.Exemption] {
  []
}

///|
test "端到端：完全一致时 pass，且报告可解析" {
  let lines : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\"}}",
  ]
  let evaluation = @model.evaluate(
    lines,
    lines,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Error,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.verdict().to_string(), "pass")
  assert_eq(evaluation.counts().cases(), 1)
  assert_eq(evaluation.counts().matched(), 1)
  assert_eq(evaluation.counts().diff(), 0)
  let text = evaluation.report().stringify()
  assert_true(text.contains("\"verdict\":\"pass\""))
  assert_true(text.contains("\"not_proven\""))
}

///|
test "端到端：退出码不同时 fail 且计数正确" {
  let expected : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let observed : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":1}}",
  ]
  let evaluation = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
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
  assert_eq(evaluation.counts().cases(), 2)
  assert_eq(evaluation.counts().matched(), 1)
  assert_eq(evaluation.counts().diff(), 1)
  assert_true(evaluation.counts().is_consistent())
}

///|
test "端到端：not_proven 四维度必须出现在报告里" {
  let expected : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"error\":\"TypeError\"}}",
  ]
  let evaluation = @model.evaluate(
    expected,
    expected,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Error,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.not_proven().length(), 4)
  assert_eq(evaluation.not_proven()[0], "错误分支：无（全部覆盖）")
  assert_eq(evaluation.not_proven()[3], "新输入探测：未做")
}

///|
test "端到端：构建失败一定 fail" {
  let lines : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let evaluation = @model.evaluate(
    lines,
    lines,
    no_exempt(),
    0,
    false,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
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
}

///|
test "VR-02 出现 CRLF 时报告 loosened=crlf" {
  let crlf = "\r\n"
  let expected : Array[String] = [
    hdr(),
    call_line_json("c0001", obj1("stdout", Json::string("a" + crlf))),
  ]
  let observed : Array[String] = [
    hdr(),
    call_line_json("c0001", obj1("stdout", Json::string("a" + crlf))),
  ]
  let evaluation = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Error,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  let text = evaluation.report().stringify()
  assert_true(text.contains("crlf"))
}

///|
test "extra 用例不扣减 matched，计数仍一致" {
  let expected : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let observed : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let evaluation = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Pass,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.counts().cases(), 1)
  assert_eq(evaluation.counts().matched(), 1)
  assert_eq(evaluation.counts().diff(), 0)
  assert_true(evaluation.counts().is_consistent())
  assert_eq(evaluation.verdict().to_string(), "fail")
}

///|
test "VR-30 构建失败在 diffs 中出现 kind=build" {
  let lines : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let evaluation = @model.evaluate(
    lines,
    lines,
    no_exempt(),
    0,
    false,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Pass,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  let text = evaluation.report().stringify()
  assert_true(text.contains("verdict"))
  assert_true(text.contains("build"))
}

///|
test "VR-28 跳过用例计入 skipped 且不产生 missing 差异" {
  let expected : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let observed : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let skips : Array[(String, String)] = [("c0002", "driver-skip")]
  let evaluation = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    skips~,
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Pass,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.counts().cases(), 2)
  assert_eq(evaluation.counts().matched(), 1)
  assert_eq(evaluation.counts().diff(), 0)
  assert_eq(evaluation.counts().skipped(), 1)
  assert_true(evaluation.counts().is_consistent())
  // W44 / CS-56：skipped 用例不计入裁决（不得 verdict=fail 但 diffs=[]）
  assert_eq(evaluation.verdict().to_string(), "pass")
  assert_true(evaluation.report().stringify().contains("driver-skip"))
}

///|
test "VR-17 回退用例默认导致 fail 且计入 fallback" {
  let lines : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let fallbacks : Array[String] = ["c0001"]
  let evaluation = @model.evaluate(
    lines,
    lines,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    fallbacks~,
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Pass,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.counts().fallback(), 1)
  assert_true(evaluation.counts().is_consistent())
  assert_eq(evaluation.verdict().to_string(), "fail")
}

///|
test "VR-17 --allow-fallback 时回退不再导致 fail" {
  let lines : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let fallbacks : Array[String] = ["c0001"]
  let evaluation = @model.evaluate(
    lines,
    lines,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    fallbacks~,
    allow_fallback=true,
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Fail,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.verdict().to_string(), "pass")
  assert_eq(evaluation.counts().fallback(), 1)
}

///|
test "VR-19 端口源码含 3 个录制字面量时 verdict=fail 且报告含 warnings" {
  let expected : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"alpha-value-1\"}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"beta-value-2\"}}",
    "{\"t\":\"call\",\"id\":\"c0003\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"gamma-value-3\"}}",
  ]
  let evaluation = @model.evaluate(
    expected,
    expected,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    port_source="alpha-value-1 beta-value-2 gamma-value-3",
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
  let text = evaluation.report().stringify()
  assert_true(text.contains("suspected-hardcode"))
  assert_true(text.contains("alpha-value-1"))
  assert_true(text.contains("warnings"))
}

///|
test "VR-19 干净源码不得导致 fail" {
  let lines : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"alpha-value-1\"}}",
  ]
  let evaluation = @model.evaluate(
    lines,
    lines,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    port_source="fn port() -> String { compute() }",
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Fail,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.verdict().to_string(), "pass")
}

///|
test "VR-26 ④ fuzz 有不一致时 verdict=fail 且 not_proven 反映实况" {
  let lines : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let evaluation = @model.evaluate(
    lines,
    lines,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    fuzz=@model.FuzzSummary::new(true, 8, 2),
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
  assert_true(evaluation.not_proven()[3].contains("2 处不一致"))
}

///|
test "VR-26 ④ fuzz 已跑且无不一致时 pass" {
  let lines : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let evaluation = @model.evaluate(
    lines,
    lines,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    fuzz=@model.FuzzSummary::new(true, 8, 0),
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Fail,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  assert_eq(evaluation.verdict().to_string(), "pass")
  assert_true(evaluation.not_proven()[3].contains("无不一致"))
}

///|
test "VR-02 出现易变 HTTP 头时报告 loosened=http-headers" {
  let expected : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"headers\":{\"date\":\"A\"}}}",
  ]
  let observed : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"headers\":{\"date\":\"B\"}}}",
  ]
  let evaluation = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Error,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  let text = evaluation.report().stringify()
  assert_true(text.contains("http-headers"))
}

///|
test "VR-12 豁免超过 20% 时报告可见告警且 not_proven 置顶" {
  let expected : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"a\"}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"a\"}}",
    "{\"t\":\"call\",\"id\":\"c0003\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"a\"}}",
  ]
  let observed : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"b\"}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"a\"}}",
    "{\"t\":\"call\",\"id\":\"c0003\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"a\"}}",
  ]
  let ex = @model.Exemption::new(
    "c0001",
    @model.Stdout,
    "版本差异",
    "alice",
  ) catch {
    _ => @model.Exemption::new("", @model.Stdout, "", "")
  }
  let evaluation = @model.evaluate(
    expected,
    observed,
    [ex],
    1,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ =>
      @model.Evaluation::without_cases(
        @model.Verdict::Error,
        Json::null(),
        [],
        @model.Counts::new(0, 0, 0, 0, 0),
      )
  }
  let text = evaluation.report().stringify()
  assert_true(text.contains("exemption-ratio"))
  assert_true(evaluation.not_proven()[0].contains("豁免面过大"))
}

///|
test "CS-50 / VR-02：路径占位符参与比较时 loosened 记 paths" {
  let expected : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"$ROOT/out.txt\\n\"}}",
  ]
  let observed : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"/proj/out.txt\\n\"}}",
  ]
  let roots = @model.PathRoots::new("", "/proj", "")
  let evaluation = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    roots~,
  ) catch {
    _ => fail("evaluate failed")
  }
  assert_eq(evaluation.verdict().to_string(), "pass")
  assert_true(evaluation.report().stringify().contains("\"paths\""))
  let plain : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\"}}",
  ]
  let plain_eval = @model.evaluate(
    plain,
    plain,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    roots~,
  ) catch {
    _ => fail("evaluate failed")
  }
  assert_true(!plain_eval.report().stringify().contains("\"paths\""))
}

///|
test "VR-01 第 7 步 / VR-02：声明 elapsed/memory 时 loosened 记录，未声明不归一" {
  let declared = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"},\"nondeterministic\":[\"elapsed\",\"memory\"]}"
  let expected : Array[String] = [
    declared, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"took 12ms mem 64mb\\n\"}}",
  ]
  let observed : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"took 7 ms mem 128mb\\n\"}}",
  ]
  let evaluation = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ => fail("evaluate failed")
  }
  assert_eq(evaluation.verdict().to_string(), "pass")
  let report = evaluation.report().stringify()
  assert_true(report.contains("\"elapsed\""))
  assert_true(report.contains("\"memory\""))
  let strict_eval = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    strict=true,
  ) catch {
    _ => fail("evaluate failed")
  }
  assert_eq(strict_eval.verdict().to_string(), "fail")
  let strict_report = strict_eval.report().stringify()
  assert_true(!strict_report.contains("\"elapsed\""))
  assert_true(!strict_report.contains("\"memory\""))
  let undeclared : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"took 12ms mem 64mb\\n\"}}",
  ]
  let undeclared_eval = @model.evaluate(
    undeclared,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ => fail("evaluate failed")
  }
  assert_eq(undeclared_eval.verdict().to_string(), "fail")
  assert_true(!undeclared_eval.report().stringify().contains("\"elapsed\""))
}

///|
test "MF-13 / CS-52：manifest 与 header 的 nondeterministic 不一致时警告（以录制为准）" {
  let expected : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"took 12ms\\n\"}}",
  ]
  let observed : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"took 9ms\\n\"}}",
  ]
  let evaluation = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    manifest_nondeterministic=["elapsed"],
  ) catch {
    _ => fail("evaluate failed")
  }
  assert_eq(evaluation.verdict().to_string(), "fail")
  let report = evaluation.report().stringify()
  assert_true(report.contains("\"nondeterministic-mismatch\""))
  assert_true(
    report.contains("manifest.nondeterministic 与录制 header 不一致"),
  )
  let ok_eval = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    manifest_nondeterministic=[],
  ) catch {
    _ => fail("evaluate failed")
  }
  assert_true(
    !ok_eval.report().stringify().contains("nondeterministic-mismatch"),
  )
}

///|
test "CS-53 / VR-02：strict 下未放行的步骤不得登记 loosened" {
  let header = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"hello\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let expected : Array[String] = [
    header, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\\r\\n\",\"headers\":{\"date\":\"x\"}}}",
  ]
  let observed : Array[String] = [
    header, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\\n\",\"headers\":{\"date\":\"y\"}}}",
  ]
  let strict_eval = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    strict=true,
  ) catch {
    _ => fail("evaluate failed")
  }
  let strict_report = strict_eval.report().stringify()
  assert_true(!strict_report.contains("\"crlf\""))
  assert_true(!strict_report.contains("\"http-headers\""))
  let loose_eval = @model.evaluate(
    expected,
    observed,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
  ) catch {
    _ => fail("evaluate failed")
  }
  let loose_report = loose_eval.report().stringify()
  assert_true(loose_report.contains("\"crlf\""))
  assert_true(loose_report.contains("\"http-headers\""))
}

///|
test "MF-11 / CS-55：manifest.toolchain.moon 不一致只告警（不阻断 verdict）" {
  let lines : Array[String] = [
    hdr(),
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"stdout\":\"ok\"}}",
  ]
  let evaluation = @model.evaluate(
    lines,
    lines,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20261207",
    mbt_any_version="0.0.1",
    manifest_moon_version="0.1.20260703",
  ) catch {
    _ => fail("evaluate failed")
  }
  assert_eq(evaluation.verdict().to_string(), "pass")
  let report = evaluation.report().stringify()
  assert_true(report.contains("toolchain-mismatch"))
  assert_true(
    report.contains("manifest.toolchain.moon 与当前工具链不一致"),
  )
  let same = @model.evaluate(
    lines,
    lines,
    no_exempt(),
    0,
    true,
    true,
    moon_version="0.1.20261207",
    mbt_any_version="0.0.1",
    manifest_moon_version="0.1.20261207",
  ) catch {
    _ => fail("evaluate failed")
  }
  assert_true(!same.report().stringify().contains("toolchain-mismatch"))
  // CORE-013：探测失败（current=unknown）时不得下"不一致"的结论
  let unknown_eval = @model.evaluate(
    lines,
    lines,
    no_exempt(),
    0,
    true,
    true,
    moon_version="unknown",
    mbt_any_version="0.0.1",
    manifest_moon_version="0.1.20261218",
  ) catch {
    _ => fail("evaluate failed")
  }
  assert_eq(unknown_eval.verdict().to_string(), "pass")
  let unknown_report = unknown_eval.report().stringify()
  assert_true(!unknown_report.contains("toolchain-mismatch"))
  assert_true(unknown_report.contains("toolchain-unknown"))
  assert_true(unknown_report.contains("当前工具链版本无法探测"))
  assert_true(
    unknown_report.contains("未比较 manifest.toolchain.moon=0.1.20261218"),
  )
}
