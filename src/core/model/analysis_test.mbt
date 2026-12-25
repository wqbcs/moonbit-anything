///|
fn action_count(lines : Array[String]) -> Int32 {
  if lines.length() == 0 {
    0
  } else {
    lines.length() - 1
  }
}

///|
test "VR-26 覆盖统计从录制推出：无 stdin 维度、未校验文件" {
  let lines : Array[String] = [
    "{\"t\":\"header\"}", "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{\"stdin\":\"\"},\"expect\":{\"exit\":0}}",
    "{\"t\":\"call\",\"id\":\"c0002\",\"input\":{},\"expect\":{\"error\":\"TypeError\"}}",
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
    "{\"t\":\"header\"}", "{\"t\":\"call\",\"id\":\"c0001\",\"input\":{},\"expect\":{\"error\":\"TypeError\"}}",
  ]
  let coverage = @model.summarize_coverage(lines, true) catch {
    _ => @model.Coverage::new(0, true, true)
  }
  let np = @model.not_proven_from(coverage, 0, true)
  assert_eq(np.lines()[0], "错误分支：无（全部覆盖）")
}

///|
test "action_count 不把 header 计入" {
  let lines : Array[String] = ["h", "a", "b"]
  assert_eq(action_count(lines), 2)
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
test "CS-07 coverage_json 字段齐全" {
  let coverage = @model.Coverage::new(2, false, false)
  let json = @model.coverage_json(coverage, @model.FuzzSummary::new(true, 5, 0))
  let text = json.stringify()
  assert_true(text.contains("error_branches"))
  assert_true(text.contains("dimensions_uncovered"))
  assert_true(text.contains("surfaces_unchecked"))
  assert_true(text.contains("fuzz"))
  let parsed = @json.parse(text.clamped_view())
  match parsed {
    Object(root) =>
      match root.get("error_branches") {
        Some(Object(branches)) =>
          match branches.get("total") {
            Some(value) => assert_eq(value.stringify(), "2")
            _ => assert_true(false)
          }
        _ => assert_true(false)
      }
    _ => assert_true(false)
  }
}
