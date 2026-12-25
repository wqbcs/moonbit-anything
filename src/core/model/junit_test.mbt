///|
test "IO-02 JUnit 输出包含 testsuite 与 failure 的 kind" {
  let fields : Array[@model.FieldDiff] = [
    @model.FieldDiff::new("$.title", "\"a\"", "\"b\""),
  ]
  let diffs : Array[@model.CaseDiff] = [
    @model.CaseDiff::new("c0007", @model.BodyField, fields),
  ]
  let xml = @model.to_junit(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Fail,
    diffs~,
    not_proven=["错误分支未覆盖 (0/6)"],
  )
  assert_true(xml.contains("<testsuite"))
  assert_true(xml.contains("failures=\"1\""))
  assert_true(xml.contains("body-field"))
  assert_true(xml.contains("$.title"))
}

///|
test "IO-03 not_proven 进入 skipped，不得丢弃" {
  let empty : Array[@model.CaseDiff] = []
  let xml = @model.to_junit(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Pass,
    diffs=empty,
    not_proven=["新输入探测：未做"],
  )
  assert_true(xml.contains("<skipped"))
  assert_true(xml.contains("新输入探测：未做"))
}

///|
test "JUnit 必须转义 XML 特殊字符" {
  let fields : Array[@model.FieldDiff] = [
    @model.FieldDiff::new("$.a<b", "\"x&y\"", "\"z\""),
  ]
  let diffs : Array[@model.CaseDiff] = [
    @model.CaseDiff::new("c<1>", @model.BodyField, fields),
  ]
  let xml = @model.to_junit(
    unit="u&v",
    target="js",
    verdict=@model.Verdict::Fail,
    diffs~,
    not_proven=[],
  )
  assert_true(xml.contains("&amp;"))
  assert_true(xml.contains("&lt;"))
  assert_false(xml.contains("c<1>"))
}

///|
fn count_of(text : String, needle : String) -> Int32 {
  let mut count = 0
  let mut rest = text
  while rest.length() > 0 {
    match rest.find(needle) {
      Some(pos) => {
        count = count + 1
        rest = rest[pos + needle.length():].to_owned()
      }
      None => break
    }
  }
  count
}

///|
test "JUnit 属性计数必须与元素数一致（fail + 2 条未证明）" {
  let fields : Array[@model.FieldDiff] = []
  let diffs : Array[@model.CaseDiff] = [
    @model.CaseDiff::new("c0001", @model.Exit, fields),
  ]
  let xml = @model.to_junit(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Fail,
    diffs~,
    not_proven=["a", "b"],
  )
  assert_eq(count_of(xml, "<failure "), 1)
  assert_eq(count_of(xml, "<skipped "), 2)
  assert_true(xml.contains("failures="))
  assert_true(xml.contains("skipped="))
}

///|
test "JUnit error 裁决带 errors 属性" {
  let empty : Array[@model.CaseDiff] = []
  let xml = @model.to_junit(
    unit="hello",
    target="js",
    verdict=@model.Verdict::Error,
    diffs=empty,
    not_proven=[],
  )
  assert_true(xml.contains("errors="))
}

///|
test "JUnit 必须剔除 XML 非法控制字符" {
  let fields : Array[@model.FieldDiff] = [
    @model.FieldDiff::new("$.a", "x", "y"),
  ]
  let no_strings : Array[String] = []
  let diffs : Array[@model.CaseDiff] = [
    @model.CaseDiff::new("c0001", @model.BodyField, fields),
  ]
  let ctrl = match (1).to_char() {
    Some(ch) => ch
    None => ' '
  }
  let bad = String::from_array(['a', ctrl, 'b'])
  let xml = @model.to_junit(
    unit=bad,
    target="js",
    verdict=@model.Verdict::Fail,
    diffs~,
    not_proven=no_strings,
  )
  assert_true(xml.contains("ab"))
}
