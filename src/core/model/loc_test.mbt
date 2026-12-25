///|
test "CS-12 first_diff_location：首差异行列、前缀与相同串" {
  assert_true(@model.first_diff_location("abc", "abc") is None)
  assert_eq(@model.first_diff_location("abc", "abd"), Some((1, 3)))
  assert_eq(@model.first_diff_location("a\nb", "a\nc"), Some((2, 1)))
  assert_eq(@model.first_diff_location("ab", "abc"), Some((1, 3)))
  assert_eq(@model.first_diff_location("abc", "ab"), Some((1, 3)))
  assert_eq(@model.first_diff_location("", "x"), Some((1, 1)))
}

///|
test "CS-12 report 的 stdout/stderr 差异带 loc，exit 差异不带 loc" {
  let toolchain = Json::object(Map([]))
  let fields : Array[@model.FieldDiff] = [
    @model.FieldDiff::new("$.stdout", "\"hello\\n\"", "\"hallo\\n\""),
  ]
  let report = @model.build_report(
    unit="u",
    target="js",
    verdict=@model.Verdict::Fail,
    counts=[1, 0, 1, 0, 0],
    loosened=[],
    not_proven=[],
    skipped_reasons=[],
    diffs=[
      @model.CaseDiff::new("c0001", @model.Stdout, fields),
      @model.CaseDiff::new("c0002", @model.Exit, [
        @model.FieldDiff::new("$", "0", "1"),
      ]),
    ],
    toolchain~,
  )
  guard report is { "diffs": Array(diffs), .. } else { fail("no diffs") }
  guard diffs[0]
    is {
      "loc": { "line": Number(line, ..), "column": Number(col, ..), .. },
      ..
    } else {
    fail("expected loc on stdout diff")
  }
  assert_eq(line.to_int(), 1)
  assert_eq(col.to_int(), 2)
  guard diffs[1] is { "kind": String(kind), .. } else { fail("no kind") }
  assert_eq(kind, "exit")
  assert_false(diffs[1].stringify().contains("\"loc\""))
  // 人读明细同样带 loc 后缀
  let lines = @model.human_diff_lines(
    [@model.CaseDiff::new("c0001", @model.Stdout, fields)],
    5,
  )
  assert_true(lines[1].contains("loc=1:2"))
}
