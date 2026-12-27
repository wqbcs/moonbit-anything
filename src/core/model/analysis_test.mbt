///|
test "VR-26 覆盖统计从录制推出：无 stdin 维度、未校验文件" {
  let lines : Array[String] = [
    "{\"t\":\"header\"}", "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"stdin\":\"\"},\"expect\":{\"exit\":0}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0,\"error\":\"TypeError\"}}",
  ]
  let coverage = @model.summarize_coverage(lines, false) catch {
    _ => @model.Coverage::new(0, true, true)
  }
  assert_eq(coverage.error_total(), 1)
  assert_false(coverage.has_stdin())
  assert_false(coverage.checks_files())
  let np = @model.not_proven_from(coverage, 0, false)
  let out = np.lines()
  assert_eq(out.length(), 4)
  assert_true(out[1].contains("stdin"))
  assert_true(out[2].contains("files"))
  assert_eq(out[3], "新输入探测：未做")
}

///|
test "VR-26 错误分支全覆盖时写\"无\"" {
  let lines : Array[String] = [
    "{\"t\":\"header\"}", "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"error\":\"TypeError\"}}",
  ]
  let coverage = @model.summarize_coverage(lines, true) catch {
    _ => @model.Coverage::new(0, true, true)
  }
  let np = @model.not_proven_from(coverage, 0, true)
  assert_eq(np.lines()[0], "错误分支：无（全部覆盖）")
}

///|
test "VR-26 header 不计入动作数（Coverage::actions）" {
  let lines : Array[String] = [
    "{\"t\":\"header\"}", "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0}}",
  ]
  let coverage = @model.summarize_coverage(lines, false) catch {
    _ => fail("summarize_coverage failed")
  }
  assert_eq(coverage.actions(), 2)
}

///|
test "VR-26 ④ fuzz 未做 / 已跑无不一致 / 有不一致" {
  assert_eq(
    @model.fuzz_line(@model.FuzzSummary::none()),
    "新输入探测：未做",
  )
  assert_eq(
    @model.fuzz_line(@model.FuzzSummary::new(true, 12, 0)),
    "新输入探测：已运行 12 条，无不一致",
  )
  assert_true(
    @model.fuzz_line(@model.FuzzSummary::new(true, 12, 2)).contains(
      "2 处不一致",
    ),
  )
}

///|
test "VR-27 跑了但零样本必须写无法计算" {
  let line = @model.fuzz_line(@model.FuzzSummary::new(true, 0, 0))
  assert_true(line.contains("无法计算"))
}

///|
fn rich_recording() -> Array[String] {
  [
    "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\"}",
    "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"argv\":[\"--x\"],\"stdin\":\"in\",\"env\":{\"A\":\"1\"}},\"expect\":{\"exit\":0,\"stdout\":\"ok\"}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"exit\":0,\"error\":\"TypeError\"}}",
    "{\"t\":\"call\",\"id\":\"c0003\",\"input\":{},\"expect\":{\"exit\":0,\"error\":\"RangeError\"}}",
    "{\"t\":\"call\",\"id\":\"c0004\",\"input\":{},\"expect\":{\"exit\":0,\"status\":200,\"headers\":{\"x\":\"y\"},\"body\":\"{}\",\"stderr\":\"e\",\"files\":{\"out.txt\":\"x\"}}}",
  ]
}

///|
test "IP-14 summarize_coverage 真实统计 dimensions/surfaces" {
  let cov = @model.summarize_coverage(rich_recording(), false) catch {
    _ => fail("summarize failed")
  }
  assert_eq(cov.actions(), 4)
  assert_eq(cov.argv_covered(), 1)
  assert_eq(cov.stdin_covered(), 1)
  assert_eq(cov.env_covered(), 1)
  assert_eq(cov.error_total(), 2)
  assert_true(cov.checks_files())
  assert_true(cov.checks_http())
  assert_true(cov.checks_exit())
  assert_true(cov.checks_stdout())
  assert_true(cov.checks_stderr())
}

///|
test "IP-14 analyze_coverage evidence 与 error_covered（CS-07…CS-09）" {
  let lines = rich_recording()
  let analysis = @model.analyze_coverage(lines, false, ["c0002"], observed=true) catch {
    _ => fail("analyze failed")
  }
  assert_eq(analysis.error_covered(), 1)
  let evidence = analysis.evidence()
  let mut has_error_branch = false
  let mut has_dim_argv = false
  let mut has_surface_http = false
  for pair in evidence {
    if pair.1 == "error-branch:RangeError" && pair.0 == "c0003" {
      has_error_branch = true
    }
    if pair.1 == "dimension:argv" && pair.0 == "c0001" {
      has_dim_argv = true
    }
    if pair.1 == "surface:http" && pair.0 == "c0004" {
      has_surface_http = true
    }
    assert_true(["c0001", "c0002", "c0003", "c0004"].contains(pair.0))
  }
  assert_true(has_error_branch)
  assert_true(has_dim_argv)
  assert_true(has_surface_http)
  for pair in evidence {
    assert_false(pair.0 == "c0002" && pair.1.has_prefix("error-branch"))
  }
}

///|
test "CS-08 valid_evidence 丢弃无法回指真实 case_id 的条目" {
  let kept = @model.valid_evidence(
    [("c0001", "dimension:argv"), ("c9999", "surface:http")],
    ["c0001"],
  )
  assert_eq(kept.length(), 1)
  assert_eq(kept[0].0, "c0001")
}

///|
test "CS-07 coverage_json 字段齐全（真实数据，IP-14）" {
  let lines = rich_recording()
  let analysis = @model.analyze_coverage(lines, false, ["c0002"], observed=true) catch {
    _ => fail("analyze failed")
  }
  let json = @model.coverage_json(
    unit="u",
    target="js",
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=true,
    fuzz=@model.FuzzSummary::new(true, 5, 0),
  )
  guard json
    is {
      "schema": String(schema),
      "unit": String(unit),
      "target": String(target),
      "observed": True,
      "error_branches": {
        "covered": Number(covered, ..),
        "total": Number(total, ..),
        ..
      },
      "dimensions": Array(dims),
      "surfaces": Array(surfaces),
      "evidence": Array(evidence),
      "fuzz": { "ran": True, "status": String(fuzz_status), .. },
      ..
    } else {
    fail("bad coverage json")
  }
  assert_eq(schema, "moonbit-anything/coverage@1")
  assert_eq(unit, "u")
  assert_eq(target, "js")
  assert_eq(covered.to_int(), 1)
  assert_eq(total.to_int(), 2)
  assert_eq(dims.length(), 3)
  assert_eq(surfaces.length(), 5)
  assert_true(evidence.length() >= 3)
  assert_eq(fuzz_status, "ran")
}

///|
test "IP-14 空录制（只有 header）：零样本不伪造覆盖" {
  let lines : Array[String] = ["{\"t\":\"header\"}"]
  let analysis = @model.analyze_coverage(lines, false, [], observed=false) catch {
    _ => fail("analyze failed")
  }
  let cov = analysis.coverage()
  assert_eq(cov.actions(), 0)
  assert_eq(cov.error_total(), 0)
  assert_eq(cov.argv_covered(), 0)
  assert_eq(analysis.error_covered(), 0)
  assert_eq(analysis.evidence().length(), 0)
  let json = @model.coverage_json(
    unit="u",
    target="js",
    coverage=cov,
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=false,
    fuzz=@model.FuzzSummary::none(),
  )
  guard json
    is {
      "observed": False,
      "dimensions": Array(dims),
      "fuzz": { "status": String(status), .. },
      ..
    } else {
    fail("bad empty coverage json")
  }
  assert_eq(dims.length(), 3)
  assert_eq(status, "not run")
}

///|
test "IP-14 error_diff_case_ids 去重并保留 error/error-missing" {
  let empty : Array[@model.FieldDiff] = []
  let cases : Array[@model.CaseDiff] = [
    @model.CaseDiff::new("c0002", @model.Error, empty),
    @model.CaseDiff::new("c0002", @model.ErrorMissing, empty),
    @model.CaseDiff::new("c0001", @model.Stdout, empty),
  ]
  let ids = @model.error_diff_case_ids(cases)
  assert_eq(ids.length(), 1)
  assert_eq(ids[0], "c0002")
}

///|
/// W116 / CS-121：coverage --strict 透传到 diff_recordings——错误消息首断言片段不同在
/// 非 strict 下不算差异，strict 下产生 error 差异（error_diff_case_ids 含该 case）。
test "W116 / CS-121 coverage strict：错误消息差异仅在 strict 下计为 error_diff" {
  let header =
    #|{"t":"header","schema":"moonbit-anything/recording@1","unit":"cov","target":"js","entry":{},"pins":{"clock":"2026-01-01T00:00:00Z"}}
  let expected : Array[String] = [
    header, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"error\":{\"type\":\"TypeError\",\"message\":\"assert A\"}}}",
  ]
  let observed : Array[String] = [
    header, "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"exit\":0,\"error\":{\"type\":\"TypeError\",\"message\":\"assert B\"}}}",
  ]
  let loose_diffs = @model.diff_recordings(expected, observed) catch { _ => [] }
  assert_eq(@model.error_diff_case_ids(loose_diffs).length(), 0)
  let strict_diffs = @model.diff_recordings(expected, observed, strict=true) catch {
    _ => []
  }
  let ids = @model.error_diff_case_ids(strict_diffs)
  assert_eq(ids.length(), 1)
  assert_eq(ids[0], "c0001")
}
