///|
fn unicode_ch(code : Int32) -> Char {
  match code.to_char() {
    Some(ch) => ch
    None => '?'
  }
}

///|
fn unicode_str(codes : Array[Int32]) -> String {
  let out : Array[Char] = []
  for code in codes {
    out.push(unicode_ch(code))
  }
  String::from_array(out)
}

///|
test "W227 / CS-214 / VR-24 unicode_nfc 分解/组合/排序/Hangul/排除" {
  // 分解形式 e + U+0301 → 预组合 é（U+00E9）
  let decomposed_e = unicode_str([0x65, 0x301])
  let composed_e = unicode_str([0xE9])
  assert_eq(@model.unicode_nfc(decomposed_e), composed_e)
  assert_eq(@model.unicode_nfc(composed_e), composed_e)
  // 规范排序：不同顺序的组合标记归一后相等
  let order_a = @model.unicode_nfc(unicode_str([0x61, 0x301, 0x323]))
  let order_b = @model.unicode_nfc(unicode_str([0x61, 0x323, 0x301]))
  assert_eq(order_a, order_b)
  // Hangul 算法组合：L + V + T → 각（U+AC01）
  assert_eq(
    @model.unicode_nfc(unicode_str([0x1100, 0x1161, 0x11A8])),
    unicode_str([0xAC01]),
  )
  assert_eq(@model.unicode_nfc(unicode_str([0xAC01])), unicode_str([0xAC01]))
  // 组合排除：U+0958 被排除，NFC 保持分解序列 U+0915 U+093C
  let excluded_seq = unicode_str([0x915, 0x93C])
  assert_eq(@model.unicode_nfc(excluded_seq), excluded_seq)
  assert_eq(@model.unicode_nfc(unicode_str([0x958])), excluded_seq)
  // ASCII 快速路径不变
  assert_eq(@model.unicode_nfc("plain ascii"), "plain ascii")
}

///|
test "W227 / CS-214 / VR-24 声明 unicode-normalization 时比较前 NFC，未声明严格按码点" {
  let header_decl = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"},\"nondeterministic\":[\"unicode-normalization\"]}"
  let header_plain = "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"u\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
  let decomposed = unicode_str([0x65, 0x301])
  let composed = unicode_str([0xE9])
  let expected_line : Json = {
    "t": "call",
    "id": "c0001",
    "input": Json::empty_object(),
    "expect": { "exit": 0, "stdout": decomposed },
  }
  let observed_line : Json = {
    "t": "call",
    "id": "c0001",
    "input": Json::empty_object(),
    "expect": { "exit": 0, "stdout": composed },
  }
  let exp_text = expected_line.stringify()
  let obs_text = observed_line.stringify()
  let diffs_decl = @model.diff_recordings([header_decl, exp_text], [
    header_decl, obs_text,
  ]) catch {
    _ => []
  }
  assert_eq(diffs_decl.length(), 0)
  let diffs_plain = @model.diff_recordings([header_plain, exp_text], [
    header_plain, obs_text,
  ]) catch {
    _ => []
  }
  assert_true(diffs_plain.length() > 0)
  assert_eq(
    @model.parse_nondeterministic_dimensions("unicode-normalization") catch {
      _ => []
    },
    ["unicode-normalization"],
  )
}
