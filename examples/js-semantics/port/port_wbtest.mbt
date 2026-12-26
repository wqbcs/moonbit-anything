///|
test "CS-43 js_number: 最短往返表示 + NaN / ±Infinity / -0" {
  assert_eq(js_number(0.1 + 0.2), "0.30000000000000004")
  assert_eq(js_number(1.0 / 3.0), "0.3333333333333333")
  assert_eq(js_number(1.0e21), "1e+21")
  assert_eq(js_number(1.0e20), "100000000000000000000")
  assert_eq(js_number(1.0e-7), "1e-7")
  assert_eq(js_number(1.0e-6), "0.000001")
  assert_eq(js_number(-0.0), "0")
  assert_eq(js_number(2.0), "2")
  assert_eq(js_number(1.0 / 0.0), "Infinity")
  assert_eq(js_number(-1.0 / 0.0), "-Infinity")
  assert_eq(js_number(0.0 / 0.0), "NaN")
}

///|
test "CS-43 json_number / js_object: 非有限数 → null，整数形键升序在前" {
  assert_eq(json_number(0.0 / 0.0), "null")
  assert_eq(json_number(1.0 / 0.0), "null")
  assert_eq(json_number(-0.0), "0")
  assert_eq(
    js_object([
      ("b", "1"),
      ("2", "2"),
      ("a", "3"),
      ("1", "4"),
      ("10", "5"),
      ("01", "6"),
    ]),
    "{\"1\":4,\"2\":2,\"10\":5,\"b\":1,\"a\":3,\"01\":6}",
  )
  assert_eq(
    js_object([("1", "1"), ("a", "2"), ("0", "3")]),
    "{\"0\":3,\"1\":1,\"a\":2}",
  )
  // 4294967295 不是数组索引键（上界 4294967294），"01" 也不是（前导零）
  assert_eq(array_index_value("4294967294"), Some(4294967294L))
  assert_eq(array_index_value("4294967295"), None)
  assert_eq(array_index_value("01"), None)
}

///|
test "CS-43 compare_code_units: UTF-16 码元字典序（不是 ShortLex）" {
  // "z" 与 "aa"：ShortLex 认为 "z" < "aa"（长度 1 < 2），码元字典序认为 "aa" < "z"
  assert_eq("z".compare("aa"), -1)
  assert_true(compare_code_units("z", "aa") > 0)
  assert_true(compare_code_units("2", "10") > 0)
  assert_true(compare_code_units("A", "a") < 0)
  assert_true(compare_code_units("z", "😀") < 0)
  assert_eq(compare_code_units("ab", "ab"), 0)
}

///|
test "CS-43 utf16: 码元长度 / 码点 / 代理对切片" {
  let s = "😀"
  assert_eq(s.length(), 2)
  assert_eq(s.char_length(), 1)
  assert_eq(s[0].to_int(), 55357)
  assert_eq(s[1].to_int(), 56832)
  assert_eq(
    match s.get_char(0) {
      Some(c) => c.to_int()
      None => -1
    },
    128512,
  )
  assert_eq("a😀b".clamped_view(start=1, end=3).to_owned(), "😀")
}

///|
test "CS-43 js_string_to_number / js_parse_int: 空白、十六进制、非法输入" {
  assert_eq(js_string_to_number(" 0x10 "), 16.0)
  assert_eq(js_string_to_number(""), 0.0)
  assert_eq(js_string_to_number("1e3"), 1000.0)
  assert_eq(js_string_to_number(" 42 "), 42.0)
  assert_true(js_string_to_number("12abc") != js_string_to_number("12abc"))
  assert_eq(js_parse_int("08"), 8.0)
  assert_eq(js_parse_int("0x1f"), 31.0)
  assert_eq(js_parse_int("  -12px"), -12.0)
  assert_true(js_parse_int("abc") != js_parse_int("abc"))
}

///|
test "CS-43 JS 值模型: + 隐式转换 / == / === / 真值" {
  assert_eq(
    js_to_string(
      js_plus(JArr([JNum(1.0), JNum(2.0)]), JArr([JNum(3.0), JNum(4.0)])),
    ),
    "1,23,4",
  )
  assert_eq(js_to_string(js_plus(JObj, JStr(""))), "[object Object]")
  assert_eq(js_to_string(js_plus(JStr("5"), JNum(2.0))), "52")
  assert_eq(js_to_number(js_plus(JStr("5"), JNum(2.0))), 52.0)
  assert_eq(js_to_number(JStr("5")) - 2.0, 3.0)
  assert_eq(js_to_number(js_plus(JBool(true), JBool(true))), 2.0)
  assert_true(js_loose_eq(JNum(0.0), JStr("0")))
  assert_false(js_strict_eq(JNum(0.0), JStr("0")))
  assert_true(js_loose_eq(JNull, JUndefined))
  assert_false(js_strict_eq(JNull, JUndefined))
  assert_true(js_loose_eq(JArr([JNum(1.0)]), JNum(1.0)))
  assert_true(js_loose_eq(JStr(""), JNum(0.0)))
  assert_true(js_loose_eq(JArr([]), JBool(!js_truthy(JArr([])))))
  let nan = 0.0 / 0.0
  assert_false(js_strict_eq(JNum(nan), JNum(nan)))
}

///|
test "CS-43 js_to_upper: ß → SS（MoonBit to_upper 不做全映射）" {
  assert_eq("ß".to_upper(), "ß")
  assert_eq(js_to_upper("ß"), "SS")
  assert_eq(js_to_upper("ﬁ"), "FI")
  assert_eq(js_to_upper("abc"), "ABC")
}

///|
test "CS-43 js_slice_units / js_math_round / json_array" {
  assert_eq(js_slice_units("abcdef", 1, -1), "bcde")
  assert_eq(js_slice_units("abcdef", -3, -1), "de")
  assert_eq(js_slice_units("abc", 5, 9), "")
  assert_eq(js_number(js_math_round(-0.5)), "0")
  assert_eq(js_math_round(-2.5), -2.0)
  assert_eq(js_math_round(2.5), 3.0)
  assert_eq(js_math_round(1.5), 2.0)
  assert_eq(json_array([json_quote("a"), "1"]), "[\"a\",1]")
  assert_eq(json_quote("a\"b\n"), "\"a\\\"b\\n\"")
}
