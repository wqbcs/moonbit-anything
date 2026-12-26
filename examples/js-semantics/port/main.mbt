///|
/// examples/js-semantics 的 MoonBit 端口（native，CS-43 / IP-27）。
/// 契约：argv[1] 为用例名；输出一行 JSON `{"case":<name>,"result":<value>}`，退出码 0。
/// 用 MoonBit 复现 JS 语义（数值格式、JSON 键序、UTF-16 字符串、类型强制、== / +、字符串 API），
/// 行为对齐 `examples/js-semantics/original.js`。

///|
fn json_quote(s : String) -> String {
  let out = StringBuilder()
  out.write_char('"')
  for c in s {
    match c {
      '"' => out.write_string("\\\"")
      '\\' => out.write_string("\\\\")
      '\n' => out.write_string("\\n")
      '\r' => out.write_string("\\r")
      '\t' => out.write_string("\\t")
      '\u{08}' => out.write_string("\\b")
      '\u{0C}' => out.write_string("\\f")
      _ =>
        if c.to_int() < 0x20 {
          out.write_string("\\u00" + hex2(c.to_int()))
        } else {
          out.write_char(c)
        }
    }
  }
  out.write_char('"')
  out.to_string()
}

///|
fn hex2(n : Int32) -> String {
  let digits = "0123456789abcdef"
  let hi = match digits.get_char(n / 16) {
    Some(c) => c
    None => '0'
  }
  let lo = match digits.get_char(n % 16) {
    Some(c) => c
    None => '0'
  }
  String::make(1, hi) + String::make(1, lo)
}

///|
/// ECMAScript Number::toString 的等价实现：MoonBit native 的 Double::to_string
/// 已是最短往返表示（0.1+0.2、1e21、1e-7 等实测与 Node 一致，见 port_test.mbt），
/// 这里只补齐 JS 的 NaN / ±Infinity / -0 规则。
fn js_number(d : Double) -> String {
  if d != d {
    return "NaN"
  }
  if d == 1.0 / 0.0 {
    return "Infinity"
  }
  if d == -1.0 / 0.0 {
    return "-Infinity"
  }
  if d == 0.0 {
    return "0"
  }
  d.to_string()
}

///|
/// JSON.stringify 对数字的规则：非有限数 → null；-0 → 0。
fn json_number(d : Double) -> String {
  if d != d || d == 1.0 / 0.0 || d == -1.0 / 0.0 {
    "null"
  } else {
    js_number(d)
  }
}

///|
fn json_bool(b : Bool) -> String {
  if b {
    "true"
  } else {
    "false"
  }
}

///|
fn json_array(items : Array[String]) -> String {
  "[" + items.join(",") + "]"
}

///|
/// 数组索引键（"0"…"4294967294" 且无前导零）的数值；不是则 None。
fn array_index_value(key : String) -> Int64? {
  let n = key.length()
  if n == 0 || n > 10 {
    return None
  }
  if n > 1 && key[0] == '0' {
    return None
  }
  let mut value : Int64 = 0
  for i in 0..<n {
    let u = key[i]
    if u < '0' || u > '9' {
      return None
    }
    value = value * 10 + (u - '0').to_int().to_int64()
  }
  if value <= 4294967294 {
    Some(value)
  } else {
    None
  }
}

///|
/// 复现 JSON.stringify 的键序：数组索引键按数值升序排在前，其余键保持插入序。
fn js_object(fields : Array[(String, String)]) -> String {
  let indexed : Array[(Int64, String, String)] = []
  let others : Array[(String, String)] = []
  for field in fields {
    let (key, value) = field
    match array_index_value(key) {
      Some(n) => indexed.push((n, key, value))
      None => others.push((key, value))
    }
  }
  indexed.sort_by((a, b) => a.0.compare(b.0))
  let out = StringBuilder()
  out.write_char('{')
  let mut first = true
  for entry in indexed {
    if !first {
      out.write_char(',')
    }
    first = false
    out.write_string(json_quote(entry.1))
    out.write_char(':')
    out.write_string(entry.2)
  }
  for entry in others {
    if !first {
      out.write_char(',')
    }
    first = false
    out.write_string(json_quote(entry.0))
    out.write_char(':')
    out.write_string(entry.1)
  }
  out.write_char('}')
  out.to_string()
}

///|
/// UTF-16 码元字典序比较（MoonBit 的 String 比较是 ShortLex，不能直接用）。
fn compare_code_units(a : String, b : String) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  let mut i = 0
  while i < n {
    if a[i] != b[i] {
      return if a[i] < b[i] { -1 } else { 1 }
    }
    i += 1
  }
  a.length().compare(b.length())
}

///|
// ---------- JS 值模型（ToPrimitive / ToString / ToNumber / == / + / !） ----------

///|
enum JsVal {
  JNull
  JUndefined
  JBool(Bool)
  JNum(Double)
  JStr(String)
  JArr(Array[JsVal])
  JObj
}

///|
fn js_to_string(v : JsVal) -> String {
  match v {
    JNull => "null"
    JUndefined => "undefined"
    JBool(true) => "true"
    JBool(false) => "false"
    JNum(d) => js_number(d)
    JStr(s) => s
    JArr(items) =>
      items
      .map(item => {
        match item {
          JNull | JUndefined => ""
          _ => js_to_string(item)
        }
      })
      .join(",")
    JObj => "[object Object]"
  }
}

///|
fn js_string_to_number(s : String) -> Double {
  let t = s.trim().to_owned()
  if t.is_empty() {
    return 0.0
  }
  if t == "Infinity" || t == "+Infinity" {
    return 1.0 / 0.0
  }
  if t == "-Infinity" {
    return -1.0 / 0.0
  }
  if t.length() > 2 && (t.has_prefix("0x") || t.has_prefix("0X")) {
    return match hex_value(t[2:].to_owned()) {
      Some(value) => value
      None => 0.0 / 0.0
    }
  }
  if is_decimal_literal(t) {
    let d : Double = @string.from_str(t) catch { _ => 0.0 / 0.0 }
    d
  } else {
    0.0 / 0.0
  }
}

///|
fn hex_value(digits : String) -> Double? {
  if digits.is_empty() {
    return None
  }
  let mut value = 0.0
  for i in 0..<digits.length() {
    let u = digits[i]
    let d = if u >= '0' && u <= '9' {
      u - '0'
    } else if u >= 'a' && u <= 'f' {
      u - 'a' + 10
    } else if u >= 'A' && u <= 'F' {
      u - 'A' + 10
    } else {
      return None
    }
    value = value * 16.0 + d.to_int().to_double()
  }
  Some(value)
}

///|
fn is_decimal_literal(t : String) -> Bool {
  let n = t.length()
  let mut i = 0
  if i < n && (t[i] == '+' || t[i] == '-') {
    i += 1
  }
  let mut digits = 0
  while i < n && t[i] >= '0' && t[i] <= '9' {
    digits += 1
    i += 1
  }
  if i < n && t[i] == '.' {
    i += 1
    while i < n && t[i] >= '0' && t[i] <= '9' {
      digits += 1
      i += 1
    }
  }
  if digits == 0 {
    return false
  }
  if i < n && (t[i] == 'e' || t[i] == 'E') {
    i += 1
    if i < n && (t[i] == '+' || t[i] == '-') {
      i += 1
    }
    let mut exp_digits = 0
    while i < n && t[i] >= '0' && t[i] <= '9' {
      exp_digits += 1
      i += 1
    }
    if exp_digits == 0 {
      return false
    }
  }
  i == n
}

///|
/// parseInt：去前导空白、可选正负号、0x 十六进制或十进制前导数字，无数字 → NaN。
fn js_parse_int(s : String) -> Double {
  let t = s.trim_start().to_owned()
  let n = t.length()
  let mut i = 0
  let mut sign = 1.0
  if i < n && (t[i] == '+' || t[i] == '-') {
    if t[i] == '-' {
      sign = -1.0
    }
    i += 1
  }
  if i + 1 < n && t[i] == '0' && (t[i + 1] == 'x' || t[i + 1] == 'X') {
    let mut j = i + 2
    let mut value = 0.0
    let mut count = 0
    while j < n {
      let u = t[j]
      let d = if u >= '0' && u <= '9' {
        u - '0'
      } else if u >= 'a' && u <= 'f' {
        u - 'a' + 10
      } else if u >= 'A' && u <= 'F' {
        u - 'A' + 10
      } else {
        break
      }
      value = value * 16.0 + d.to_int().to_double()
      count += 1
      j += 1
    }
    if count == 0 {
      return 0.0 / 0.0
    }
    return sign * value
  }
  let mut value = 0.0
  let mut count = 0
  while i < n && t[i] >= '0' && t[i] <= '9' {
    value = value * 10.0 + (t[i] - '0').to_int().to_double()
    count += 1
    i += 1
  }
  if count == 0 {
    0.0 / 0.0
  } else {
    sign * value
  }
}

///|
fn js_to_number(v : JsVal) -> Double {
  match v {
    JNull => 0.0
    JUndefined => 0.0 / 0.0
    JBool(true) => 1.0
    JBool(false) => 0.0
    JNum(d) => d
    JStr(s) => js_string_to_number(s)
    JArr(_) | JObj => js_string_to_number(js_to_string(v))
  }
}

///|
fn js_to_primitive(v : JsVal) -> JsVal {
  match v {
    JArr(_) | JObj => JStr(js_to_string(v))
    _ => v
  }
}

///|
fn js_plus(a : JsVal, b : JsVal) -> JsVal {
  let pa = js_to_primitive(a)
  let pb = js_to_primitive(b)
  match (pa, pb) {
    (JStr(_), _) | (_, JStr(_)) => JStr(js_to_string(pa) + js_to_string(pb))
    _ => JNum(js_to_number(pa) + js_to_number(pb))
  }
}

///|
fn js_truthy(v : JsVal) -> Bool {
  match v {
    JNull | JUndefined => false
    JBool(b) => b
    JNum(d) => d != 0.0 && d == d
    JStr(s) => !s.is_empty()
    JArr(_) | JObj => true
  }
}

///|
fn js_loose_eq(a : JsVal, b : JsVal) -> Bool {
  match (a, b) {
    (JNull | JUndefined, JNull | JUndefined) => true
    (JNull | JUndefined, _) | (_, JNull | JUndefined) => false
    (JBool(x), _) => js_loose_eq(JNum(if x { 1.0 } else { 0.0 }), b)
    (_, JBool(y)) => js_loose_eq(a, JNum(if y { 1.0 } else { 0.0 }))
    (JNum(x), JNum(y)) => x == y
    (JStr(x), JStr(y)) => x == y
    (JNum(x), JStr(s)) => x == js_string_to_number(s)
    (JStr(s), JNum(y)) => js_string_to_number(s) == y
    (JArr(_) | JObj, JNum(_) | JStr(_)) => js_loose_eq(JStr(js_to_string(a)), b)
    (JNum(_) | JStr(_), JArr(_) | JObj) => js_loose_eq(a, JStr(js_to_string(b)))
    (JArr(_), JArr(_)) | (JObj, JObj) => true
    (JArr(_), JObj) | (JObj, JArr(_)) => false
  }
}

///|
fn js_strict_eq(a : JsVal, b : JsVal) -> Bool {
  match (a, b) {
    (JNull, JNull) => true
    (JUndefined, JUndefined) => true
    (JBool(x), JBool(y)) => x == y
    (JNum(x), JNum(y)) => x == y
    (JStr(x), JStr(y)) => x == y
    (JArr(_), JArr(_)) | (JObj, JObj) => true
    _ => false
  }
}

///|
fn js_math_round(x : Double) -> Double {
  // ECMAScript Math.round：floor(x + 0.5)（向 +∞ 取半）
  (x + 0.5).floor()
}

///|
/// JS 的 slice(start, end)：单位是 UTF-16 码元，负值从末尾倒数。
fn js_slice_units(s : String, start : Int32, end : Int32) -> String {
  let len = s.length()
  let mut a = if start < 0 { len + start } else { start }
  if a < 0 {
    a = 0
  }
  if a > len {
    a = len
  }
  let mut b = if end < 0 { len + end } else { end }
  if b < 0 {
    b = 0
  }
  if b > len {
    b = len
  }
  if b <= a {
    return ""
  }
  s.clamped_view(start=a, end=b).to_owned()
}

///|
/// JS 的全大写映射（SpecialCasing）：ß → SS、ﬁ → FI；其余按简单映射。
fn js_to_upper(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    if c == 'ß' {
      out.write_string("SS")
    } else if c == 'ﬁ' {
      out.write_string("FI")
    } else {
      out.write_string(String::make(1, c).to_upper())
    }
  }
  out.to_string()
}

///|
fn case_float_format() -> String {
  json_array([
    json_quote(js_number(0.1 + 0.2)),
    json_quote(js_number(1.0 / 3.0)),
    json_quote(js_number(1.0e21)),
    json_quote(js_number(1.0e20)),
    json_quote(js_number(1.0e-7)),
    json_quote(js_number(1.0e-6)),
    json_quote(js_number(-0.0)),
    json_quote(js_number(2.0)),
    json_quote(js_number(123456789.123456789)),
    json_quote(js_number(1.7976931348623157e308)),
    json_quote(js_number(5.0e-324)),
  ])
}

///|
fn case_json_numbers() -> String {
  let inf = 1.0 / 0.0
  js_object([
    ("nan", json_number(0.0 / 0.0)),
    ("inf", json_number(inf)),
    ("ninf", json_number(-inf)),
    ("negzero", json_number(-0.0)),
    ("big", json_number(1.0e21)),
    ("frac", json_number(0.1 + 0.2)),
  ])
}

///|
fn case_json_key_order() -> String {
  let direct = js_object([
    ("b", "1"),
    ("2", "2"),
    ("a", "3"),
    ("1", "4"),
    ("10", "5"),
    ("01", "6"),
  ])
  let parsed = js_object([("1", "1"), ("a", "2"), ("0", "3")])
  js_object([("direct", direct), ("parsed", parsed)])
}

///|
fn case_array_sort() -> String {
  let nums : Array[Int32] = [10, 9, 1, 2, 100]
  let def = nums.copy()
  def.sort_by((a, b) => compare_code_units(a.to_string(), b.to_string()))
  let strs = ["b", "a", "B", "A", "😀", "z"]
  strs.sort_by(compare_code_units)
  let num = nums.copy()
  num.sort_by((a, b) => a.compare(b))
  js_object([
    ("def", json_array(def.map(n => json_number(n.to_double())))),
    ("strs", json_array(strs.map(json_quote))),
    ("num", json_array(num.map(n => json_number(n.to_double())))),
  ])
}

///|
fn case_utf16_string() -> String {
  let s = "😀"
  let t = "a😀b"
  let cp = match s.get_char(0) {
    Some(c) => c.to_int()
    None => -1
  }
  let pair = t.clamped_view(start=1, end=3).to_owned()
  js_object([
    ("len", json_number(s.length().to_double())),
    ("cp", json_number(cp.to_double())),
    ("hi", json_number(s[0].to_int().to_double())),
    ("lo", json_number(s[1].to_int().to_double())),
    ("spread", json_number(s.char_length().to_double())),
    ("slice", json_quote(pair)),
    ("idx", json_quote(pair)),
  ])
}

///|
fn case_number_coercion() -> String {
  js_object([
    ("hex", json_number(js_string_to_number(" 0x10 "))),
    ("empty", json_number(js_string_to_number(""))),
    ("exp", json_number(js_string_to_number("1e3"))),
    ("junk", json_number(js_string_to_number("12abc"))),
    ("ws", json_number(js_string_to_number(" 42 "))),
    ("p08", json_number(js_parse_int("08"))),
    ("phex", json_number(js_parse_int("0x1f"))),
    ("pneg", json_number(js_parse_int("  -12px"))),
    ("unary", json_number(js_string_to_number("3.5"))),
    ("nulladd", json_number(js_to_number(js_plus(JNull, JNum(1.0))))),
    ("booladd", json_number(js_to_number(js_plus(JBool(true), JBool(true))))),
    ("sub", json_number(js_to_number(JStr("5")) - 2.0)),
    ("concat", json_quote(js_to_string(js_plus(JStr("5"), JNum(2.0))))),
  ])
}

///|
fn case_math_round() -> String {
  js_object([
    ("neg", json_number(js_math_round(-0.5))),
    ("half", json_number(js_math_round(0.5))),
    ("twohalf", json_number(js_math_round(2.5))),
    ("negtwohalf", json_number(js_math_round(-2.5))),
    ("onehalf", json_number(js_math_round(1.5))),
    ("max", json_number(-1.0 / 0.0)),
    ("min", json_number(1.0 / 0.0)),
    ("floor", json_number((-0.5).floor())),
    ("ceil", json_number((-0.5).ceil())),
    ("modneg", json_number((-7 % 3).to_double())),
    ("modneg2", json_number((7 % -3).to_double())),
  ])
}

///|
fn case_js_coercion() -> String {
  js_object([
    (
      "arr",
      json_quote(
        js_to_string(
          js_plus(JArr([JNum(1.0), JNum(2.0)]), JArr([JNum(3.0), JNum(4.0)])),
        ),
      ),
    ),
    ("obj", json_quote(js_to_string(js_plus(JObj, JStr(""))))),
    ("empty", json_quote(js_to_string(js_plus(JArr([]), JObj)))),
    ("both", json_quote(js_to_string(js_plus(JArr([]), JArr([]))))),
    ("nullArr", json_quote(js_to_string(js_plus(JArr([JNull]), JStr(""))))),
    (
      "undefArr",
      json_quote(js_to_string(js_plus(JArr([JUndefined]), JStr("")))),
    ),
    ("sNull", json_quote(js_to_string(JNull))),
    ("sNegZero", json_quote(js_to_string(JNum(-0.0)))),
    ("sArr", json_quote(js_to_string(JArr([JNull])))),
    ("sObj", json_quote(js_to_string(JObj))),
  ])
}

///|
fn case_equality() -> String {
  let nan = 0.0 / 0.0
  js_object([
    ("looseStr", json_bool(js_loose_eq(JNum(0.0), JStr("0")))),
    ("strictStr", json_bool(js_strict_eq(JNum(0.0), JStr("0")))),
    ("nullUndef", json_bool(js_loose_eq(JNull, JUndefined))),
    ("nullUndefStrict", json_bool(js_strict_eq(JNull, JUndefined))),
    ("nan", json_bool(js_strict_eq(JNum(nan), JNum(nan)))),
    ("arrNum", json_bool(js_loose_eq(JArr([JNum(1.0)]), JNum(1.0)))),
    ("emptyZero", json_bool(js_loose_eq(JStr(""), JNum(0.0)))),
    ("arrNotArr", json_bool(js_loose_eq(JArr([]), JBool(!js_truthy(JArr([])))))),
  ])
}

///|
fn case_string_ops() -> String {
  js_object([
    ("sliceNeg", json_quote(js_slice_units("abcdef", 1, -1))),
    ("upper", json_quote(js_to_upper("ß"))),
    ("trim", json_quote(" \t x \n".trim().to_owned())),
    (
      "split",
      json_array(
        "a,,b".split(",").collect().map(part => json_quote(part.to_owned())),
      ),
    ),
    ("pad", json_quote("7".pad_start(3, '0'))),
  ])
}

///|
fn case_result(name : String) -> String? {
  match name {
    "float-format" => Some(case_float_format())
    "json-numbers" => Some(case_json_numbers())
    "json-key-order" => Some(case_json_key_order())
    "array-sort" => Some(case_array_sort())
    "utf16-string" => Some(case_utf16_string())
    "number-coercion" => Some(case_number_coercion())
    "math-round" => Some(case_math_round())
    "js-coercion" => Some(case_js_coercion())
    "equality" => Some(case_equality())
    "string-ops" => Some(case_string_ops())
    _ => None
  }
}

///|
fn main {
  let args = @env.args()
  let name = if args.length() > 1 { args[1] } else { "" }
  let result = match case_result(name) {
    Some(value) => value
    None =>
      js_object([
        ("error", json_quote("unknown-case")),
        ("case", json_quote(name)),
      ])
  }
  println(js_object([("case", json_quote(name)), ("result", result)]))
}
