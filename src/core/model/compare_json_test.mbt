///|
test "body-field 相同 JSON 无差异" {
  let left = @json.parse("{\"title\":\"a\",\"n\":1}")
  let right = @json.parse("{\"title\":\"a\",\"n\":1}")
  assert_eq(@model.compare_json(left, right).length(), 0)
}

///|
test "body-field 定位到字段路径" {
  let left = @json.parse("{\"title\":\"a\"}")
  let right = @json.parse("{\"title\":\"b\"}")
  let diffs = @model.compare_json(left, right)
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].path(), "$.title")
  assert_eq(diffs[0].expected(), "\"a\"")
  assert_eq(diffs[0].actual(), "\"b\"")
}

///|
test "body-field 嵌套对象与数组路径" {
  let left = @json.parse("{\"stats\":{\"words\":1},\"tags\":[\"x\",\"y\"]}")
  let right = @json.parse("{\"stats\":{\"words\":2},\"tags\":[\"x\",\"z\"]}")
  let diffs = @model.compare_json(left, right)
  assert_eq(diffs.length(), 2)
  let mut has_stats = false
  let mut has_tags = false
  for diff in diffs {
    if diff.path() == "$.stats.words" {
      has_stats = true
    }
    if diff.path() == "$.tags[1]" {
      has_tags = true
    }
  }
  assert_true(has_stats)
  assert_true(has_tags)
}

///|
test "body-field 缺失键与多余键" {
  let left = @json.parse("{\"a\":1}")
  let right = @json.parse("{\"b\":2}")
  let diffs = @model.compare_json(left, right)
  assert_eq(diffs.length(), 2)
  let mut found_missing = false
  let mut found_extra = false
  for diff in diffs {
    if diff.path() == "$.a" && diff.actual() == "<absent>" {
      found_missing = true
    }
    if diff.path() == "$.b" && diff.expected() == "<absent>" {
      found_extra = true
    }
  }
  assert_true(found_missing)
  assert_true(found_extra)
}

///|
test "body-field 数组长度差异" {
  let left = @json.parse("[1,2,3]")
  let right = @json.parse("[1,2]")
  let diffs = @model.compare_json(left, right)
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].path(), "$.length")
  assert_eq(diffs[0].expected(), "3")
  assert_eq(diffs[0].actual(), "2")
}

///|
test "body-field 类型不同直接报根差异" {
  let left = @json.parse("\"text\"")
  let right = @json.parse("1")
  let diffs = @model.compare_json(left, right)
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].path(), "$")
}

///|
test "body-field 含特殊字符的键使用引号路径" {
  let left = @json.parse("{\"a.b\":1}")
  let right = @json.parse("{\"a.b\":2}")
  let diffs = @model.compare_json(left, right)
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].path(), "$[\"a.b\"]")
}

///|
test "VR-23 默认按 1e-9 相对误差比较，strict 下精确比较" {
  let left = @json.parse("{\"v\":1.0}")
  let right = @json.parse("{\"v\":1.0000000001}")
  assert_eq(@model.compare_json(left, right).length(), 0)
  assert_eq(@model.compare_json(left, right, strict=true).length(), 1)
}

///|
test "VR-33 反斜杠/空键/空格键都必须加引号" {
  let cases : Array[String] = ["{\"a\\\\b\":1}", "{\"\":1}", "{\"a b\":1}"]
  let expected : Array[String] = ["$[\"a\\\\b\"]", "$[\"\"]", "$[\"a b\"]"]
  let mut i = 0
  while i < cases.length() {
    let diffs = @model.compare_json(@json.parse(cases[i]), @json.parse("{}"))
    assert_eq(diffs[0].path(), expected[i])
    i = i + 1
  }
}

///|
test "大整数溢出为 inf 时按 repr 比较（S-32）" {
  let left = @json.parse("{\"n\":10000000000000000000}")
  let right = @json.parse("{\"n\":18446744073709551616}")
  let diffs = @model.compare_json(left, right)
  assert_eq(diffs.length(), 1)
  assert_eq(diffs[0].path(), "$.n")
}

///|
test "VR-01 第 9 步：差异按路径排序输出" {
  let left = @json.parse("{\"b\":1,\"a\":1}")
  let right = @json.parse("{\"b\":2,\"a\":2}")
  let diffs = @model.compare_json(left, right)
  assert_eq(diffs[0].path(), "$.a")
  assert_eq(diffs[1].path(), "$.b")
}
