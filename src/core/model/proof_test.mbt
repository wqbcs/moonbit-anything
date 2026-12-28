///|
fn proof_full_lines() -> Array[String] {
  [
    "{\"id\":\"c0000\",\"target\":\"js\"}", "{\"id\":\"c0001\",\"t\":\"call\",\"input\":{\"argv\":[\"a\"],\"stdin\":\"in\",\"env\":{\"K\":\"V\"}},\"expect\":{\"exit\":0,\"stdout\":\"o\",\"stderr\":\"e\",\"files\":{\"a.txt\":\"x\"},\"status\":200,\"error\":\"E\"}}",
  ]
}

///|
fn proof_evaluation(verdict : @model.Verdict) -> @model.Evaluation {
  @model.Evaluation::without_cases(
    verdict,
    Json::empty_object(),
    [],
    @model.Counts::new(1, 1, 0, 0, 0),
  )
}

///|
test "CS-188 build_proof_report 全证据满足时 verdict=proven" {
  let analysis = @model.analyze_coverage(
    proof_full_lines(),
    false,
    [],
    observed=true,
  )
  let obligations = @model.build_obligations_report(
    unit="demo",
    target="js",
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=true,
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="js"),
    contract_signed=true,
    build=@model.BuildEvidence::new(true, true, "js", ""),
  )
  assert_eq(obligations.unproven(), 0)
  assert_eq(obligations.proven(), 13)
  let proof = @model.build_proof_report(
    unit="demo",
    target="js",
    evaluation=proof_evaluation(@model.Verdict::Pass),
    obligations~,
    contract_signed=true,
    build=@model.BuildEvidence::new(true, true, "js", ""),
    evidence_refs=["manifest.json", "contract.json"],
    moon_version="0.1.0",
    mbt_any_version="0.1.0",
  )
  assert_eq(proof.verdict(), "proven")
  assert_eq(proof.not_proven().length(), 0)
  match proof.json() {
    Object(root) => {
      match root.get("verdict") {
        Some(String(text)) => assert_eq(text, "proven")
        _ => assert_true(false)
      }
      match root.get("schema") {
        Some(String(text)) => assert_eq(text, "moonbit-anything/proof@1")
        _ => assert_true(false)
      }
      match root.get("obligations") {
        Some(Object(summary)) =>
          match summary.get("unproven") {
            Some(Number(value, ..)) => assert_eq(value.to_int(), 0)
            _ => assert_true(false)
          }
        _ => assert_true(false)
      }
    }
    _ => assert_true(false)
  }
  assert_true(proof.json().stringify().contains("\"build\""))
}

///|
test "CS-188 build_proof_report 缺构建/契约/fuzz 时 verdict=not_proven 且逐条列缺口" {
  let analysis = @model.analyze_coverage(
    proof_full_lines(),
    false,
    [],
    observed=true,
  )
  let build = @model.BuildEvidence::new(false, false, "js", "")
  let obligations = @model.build_obligations_report(
    unit="demo",
    target="js",
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=true,
    fuzz=@model.FuzzSummary::none(),
    contract_signed=false,
    build~,
  )
  let proof = @model.build_proof_report(
    unit="demo",
    target="js",
    evaluation=proof_evaluation(@model.Verdict::Pass),
    obligations~,
    contract_signed=false,
    build~,
    evidence_refs=[],
    moon_version="0.1.0",
    mbt_any_version="0.1.0",
  )
  assert_eq(proof.verdict(), "not_proven")
  let joined = proof.not_proven().join("\n")
  assert_true(joined.contains("contract：未签名或缺少 contract.json"))
  assert_true(joined.contains("new-input：fuzz 未运行"))
  assert_true(joined.contains("build：端口构建/测试：未执行"))
}

///|
test "CS-188 build_proof_report 评估 fail 或构建失败时 verdict=fail" {
  let analysis = @model.analyze_coverage(
    proof_full_lines(),
    false,
    [],
    observed=true,
  )
  let obligations = @model.build_obligations_report(
    unit="demo",
    target="js",
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=true,
    fuzz=@model.FuzzSummary::new(true, 2, 0, target="js"),
    contract_signed=true,
    build=@model.BuildEvidence::new(true, true, "js", ""),
  )
  let eval_fail = @model.build_proof_report(
    unit="demo",
    target="js",
    evaluation=proof_evaluation(@model.Verdict::Fail),
    obligations~,
    contract_signed=true,
    build=@model.BuildEvidence::new(true, true, "js", ""),
    evidence_refs=[],
    moon_version="0.1.0",
    mbt_any_version="0.1.0",
  )
  assert_eq(eval_fail.verdict(), "fail")
  assert_true(eval_fail.not_proven().join("\n").contains("评估 verdict=fail"))
  let build_fail = @model.build_proof_report(
    unit="demo",
    target="js",
    evaluation=proof_evaluation(@model.Verdict::Pass),
    obligations~,
    contract_signed=true,
    build=@model.BuildEvidence::new(
      true, false, "js", "moon test: total=1 failed=1",
    ),
    evidence_refs=[],
    moon_version="0.1.0",
    mbt_any_version="0.1.0",
  )
  assert_eq(build_fail.verdict(), "fail")
  assert_true(
    build_fail
    .not_proven()
    .join("\n")
    .contains("build：moon test: total=1 failed=1"),
  )
}
