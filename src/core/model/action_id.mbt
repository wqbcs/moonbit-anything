///|
/// 去掉数字部分的全部前导零（保留至少一位）
fn strip_leading_zeros(digits : String) -> String {
  let mut start = 0
  while start + 1 < digits.length() && digits.get_char(start) == Some('0') {
    start = start + 1
  }
  digits[start:].to_owned()
}

///|
/// 比较两个合法 action id（`c` + 十进制）的数值顺序。
/// 返回 -1 / 0 / 1。用"去前导零 + 长度 + 字典序"避免 Int 溢出。
pub fn compare_action_ids(a : String, b : String) -> Int32 {
  let na = strip_leading_zeros(a[1:].to_owned())
  let nb = strip_leading_zeros(b[1:].to_owned())
  if na.length() != nb.length() {
    return if na.length() < nb.length() { -1 } else { 1 }
  }
  if na == nb {
    return 0
  }
  if na < nb {
    return -1
  }
  1
}
