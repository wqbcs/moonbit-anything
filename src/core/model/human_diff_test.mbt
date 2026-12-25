///|
test "cli-surface §2 人读差异明细含 case_id/kind/path/expected/actual" {
  let fields : Array[@model.FieldDiff] = [
    @model.FieldDiff::new("$.stdout", "\"hello\"", "\"hallo\""),
    @model.FieldDiff::new("$.exit", "0", "1"),
  ]
  let cases : Array[@model.CaseDiff] = [
    @model.CaseDiff::new("c0001", @model.Stdout, fields),
  ]
  let lines = @model.human_diff_lines(cases, 50)
  // CS-25：$.stdout 文本差异追加 unified 上下文（@@ 头 + -/+ 行）
  assert_eq(lines.length(), 6)
  assert_true(lines[0].contains("case=c0001"))
  assert_true(lines[0].contains("kind=stdout"))
  assert_true(lines[1].contains("path=$.stdout"))
  assert_true(lines[1].contains("expected=\"hello\""))
  assert_true(lines[1].contains("actual=\"hallo\""))
  assert_eq(lines[2], "  @@ -1 +1 @@")
  assert_eq(lines[3], "  -hello")
  assert_eq(lines[4], "  +hallo")
  assert_true(lines[5].contains("path=$.exit"))
}

///|
test "CS-19 人读差异明细受 max_report 限制并提示省略条数" {
  let empty : Array[@model.FieldDiff] = []
  let cases : Array[@model.CaseDiff] = [
    @model.CaseDiff::new("c0001", @model.Exit, empty),
    @model.CaseDiff::new("c0002", @model.Exit, empty),
    @model.CaseDiff::new("c0003", @model.Exit, empty),
  ]
  let lines = @model.human_diff_lines(cases, 2)
  assert_eq(lines.length(), 3)
  assert_true(lines[2].contains("已省略 1 条差异"))
  // 未超限不出现省略行
  let full = @model.human_diff_lines(cases, 5)
  assert_eq(full.length(), 3)
}
