///|
test "CS-39 plan_next_steps：按证据给出确定性建议与顺序" {
  let gaps : Array[String] = [
    "错误分支：无法计算（录制未标注错误类型）", "未覆盖输入维度：argv、stdin、env",
    "未校验观测面：files、stderr、exit、stdout", "新输入探测：未做",
    "端口构建/测试：未执行（未声明端口包；--port <dir> 或 manifest.port 可声明）",
  ]
  let steps = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=gaps,
    fuzz=@model.FuzzSummary::none(),
    port_declared=false,
    dir="d",
  )
  let ids = steps.map(s => s.id())
  assert_eq(ids, [
    "review-diff", "run-fuzz", "record-error-branches", "cover-dimensions", "cover-surfaces",
    "declare-port",
  ])
  assert_true(steps[1].command().contains("moonbit-anything fuzz u --dir d"))
  // fuzz mismatches>0 → reduce 建议替代 run-fuzz；端口已声明 → 不再建议 declare-port
  let steps2 = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=["新输入探测：已运行 4 条，发现 2 处不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 2, target="native").for_target(
      "native",
    ),
    port_declared=true,
    dir="d",
  )
  let ids2 = steps2.map(s => s.id())
  assert_eq(ids2, ["review-diff", "reduce-divergence"])
  assert_true(ids2.contains("reduce-divergence"))
  assert_false(ids2.contains("run-fuzz"))
  assert_true(steps2[1].command().contains("moonbit-anything reduce u --dir d"))
  // 证据齐全 → 只给最终 gate 复核建议
  let steps3 = @model.plan_next_steps(
    unit="u",
    verdict="pass",
    not_proven=["新输入探测：已运行 4 条，无不一致"],
    fuzz=@model.FuzzSummary::new(true, 4, 0, target="native").for_target(
      "native",
    ),
    port_declared=true,
    dir="d",
  )
  assert_eq(steps3.map(s => s.id()), ["confirm-gate"])
}

///|
test "CS-39 next_json 形状：schema/unit/target/verdict/fuzz/steps" {
  let steps = @model.plan_next_steps(
    unit="u",
    verdict="fail",
    not_proven=[],
    fuzz=@model.FuzzSummary::new(true, 4, 2, target="native"),
    port_declared=true,
    dir="d",
  )
  let json = @model.next_json(
    unit="u",
    target="native",
    verdict="fail",
    fuzz=@model.FuzzSummary::new(true, 4, 2, target="native"),
    steps~,
  )
  let text = json.stringify()
  assert_true(text.contains("\"schema\":\"moonbit-anything/next@1\""))
  assert_true(text.contains("\"unit\":\"u\""))
  assert_true(text.contains("\"verdict\":\"fail\""))
  assert_true(text.contains("\"ran\":true"))
  assert_true(text.contains("\"id\":\"reduce-divergence\""))
  assert_true(text.contains("\"command\":"))
}
