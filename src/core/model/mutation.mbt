///|
/// 变异输入生成（docs/03-spec/verdict-rules.md VR-26 ④ 的前置件）。
/// 纯函数、确定性：同一输入 + 同一变体序号，永远得到同一结果。
pub fn mutate(input : String, variant : Int32) -> String {
  // 按码点操作，避免切开代理对（emoji）产生非法字符串
  let chars = input.to_array()
  let len = chars.length()
  let tail = if len == 0 { "" } else { String::from_array([chars[len - 1]]) }
  let head = if len == 0 { "" } else { String::from_array([chars[0]]) }
  let without_last = if len == 0 {
    ""
  } else {
    String::from_array(chars[:len - 1])
  }
  match variant % 6 {
    0 => input + "x"
    1 => if len == 0 { "x" } else { without_last }
    2 => if len == 0 { "xx" } else { input + tail }
    3 => if len == 0 { "X" } else { head + input }
    4 => "__fuzz__"
    _ => if len == 0 { "x" } else { "x" + String::from_array(chars[1:]) }
  }
}

///|
/// 为一批输入各生成 `per_input` 个变体（变体 0..per_input-1）。
pub fn generate_variants(
  inputs : Array[String],
  per_input : Int32,
) -> Array[String] {
  let out : Array[String] = []
  for input in inputs {
    let mut variant = 0
    while variant < per_input {
      out.push(mutate(input, variant))
      variant = variant + 1
    }
  }
  out
}
