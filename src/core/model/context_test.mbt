///|
test "CS-25 上下文：多行 stdout 差异给出 unified hunk（context=2）" {
  let expected = "\"a\\nb\\nc\\nd\\ne\\nf\\n\""
  let actual = "\"a\\nb\\nc\\nX\\ne\\nf\\n\""
  let lines = @model.human_diff_lines(
    [
      @model.CaseDiff::new("c0001", @model.Stdout, [
        @model.FieldDiff::new("$.stdout", expected, actual),
      ]),
    ],
    50,
  )
  let all = lines.join("\n")
  assert_true(all.contains("  @@ -2,5 +2,5 @@"))
  assert_true(all.contains("  -d"))
  assert_true(all.contains("  +X"))
  assert_true(all.contains("  c"))
  assert_true(all.contains("  e"))
  assert_true(all.contains("  f"))
  // 上下文外的 a 不应出现（行前缀为空格 + 单字母）
  assert_true(!all.contains("  a\n"))
}

///|
test "CS-25 上下文：超过 3 个差异块时省略并提示；超长行截断 120 字符" {
  let mut old = ""
  let mut new = ""
  let mut i = 1
  while i <= 24 {
    let line = "line-" + i.to_string()
    old = old + line + "\n"
    if i == 2 || i == 9 || i == 16 || i == 23 {
      new = new + "changed-" + i.to_string() + "\n"
    } else {
      new = new + line + "\n"
    }
    i = i + 1
  }
  let long_old = "a".repeat(200)
  let long_new = "b".repeat(200)
  let lines = @model.human_diff_lines(
    [
      @model.CaseDiff::new("c0001", @model.Stdout, [
        @model.FieldDiff::new(
          "$.stdout",
          Json::string(old).stringify(),
          Json::string(new).stringify(),
        ),
        @model.FieldDiff::new(
          "$.body",
          Json::string(long_old).stringify(),
          Json::string(long_new).stringify(),
        ),
      ]),
    ],
    50,
  )
  let text = lines.join("\n")
  assert_true(text.contains("… 省略 1 个差异块"))
  assert_true(text.contains("  @@ -1,4 +1,4 @@"))
  // 超长行被截断：不应出现 121 个连续 a
  assert_true(!text.contains("a".repeat(121)))
  assert_true(text.contains("…"))
}

///|
test "CS-25 上下文：仅末尾换行不同时退化为转义单行；非文本路径不加上下文" {
  let lines = @model.human_diff_lines(
    [
      @model.CaseDiff::new("c0001", @model.Stdout, [
        @model.FieldDiff::new(
          "$.stdout",
          Json::string("abc").stringify(),
          Json::string("abc\n").stringify(),
        ),
      ]),
    ],
    50,
  )
  let all = lines.join("\n")
  assert_true(all.contains("  -abc"))
  assert_true(all.contains("  +abc\\n"))
  let other = @model.human_diff_lines(
    [
      @model.CaseDiff::new("c0002", @model.HttpHeader, [
        @model.FieldDiff::new(
          "$.headers.x",
          Json::string("a").stringify(),
          Json::string("b").stringify(),
        ),
      ]),
    ],
    50,
  )
  assert_eq(other.length(), 2)
}

///|
test "CS-12（IP-08）字符串值字段差异产出 loc；非字符串值不产出 loc" {
  let fields : Array[@model.FieldDiff] = [
    @model.FieldDiff::new("$.body.title", "\"a\"", "\"b\""),
    @model.FieldDiff::new("$.body.count", "1", "2"),
  ]
  let report = @model.build_report(
    unit="u",
    target="js",
    verdict=@model.Verdict::Fail,
    counts=[1, 0, 1, 0, 0],
    loosened=[],
    not_proven=[],
    skipped_reasons=[],
    diffs=[@model.CaseDiff::new("c0001", @model.BodyField, fields)],
    toolchain=Json::object(Map([])),
  )
  guard report is { "diffs": Array(diffs), .. } else { fail("no diffs") }
  guard diffs[0]
    is {
      "loc": { "line": Number(line, ..), "column": Number(col, ..), .. },
      ..
    } else {
    fail("expected loc on body-field string diff")
  }
  assert_eq(line.to_int(), 1)
  assert_eq(col.to_int(), 1)
  // 只有一处 loc（数值字段不产出 loc）
  assert_eq(diffs[0].stringify().split("\"loc\"").collect().length(), 2)
}

///|
test "CS-25 $.body（JSON 文本）差异给出解码后的行级上下文与 loc" {
  let expected = "{\"a\":1,\n\"b\":2}\n"
  let actual = "{\"a\":1,\n\"b\":3}\n"
  let lines = @model.human_diff_lines(
    [
      @model.CaseDiff::new("c0001", @model.BodyField, [
        @model.FieldDiff::new(
          "$.body",
          Json::string(expected).stringify(),
          Json::string(actual).stringify(),
        ),
      ]),
    ],
    50,
  )
  let all = lines.join("\n")
  assert_true(all.contains("loc=2:5"))
  assert_true(all.contains("@@"))
  assert_true(all.contains("-\"b\":2}"))
  assert_true(all.contains("+\"b\":3}"))
}
