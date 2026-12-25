///|
/// 浮点比较（docs/03-spec/verdict-rules.md VR-23）
/// - `strict`：按 IEEE754 值比较（-0 与 0 视为相等，NaN 只与 NaN 相等）
/// - 非 strict：相对误差 ≤ 1e-9（以 max(1, |a|, |b|) 为基准）
pub fn numbers_equal(a : Double, b : Double, strict? : Bool) -> Bool {
  let is_strict = match strict {
    Some(flag) => flag
    None => false
  }
  if a.is_nan() || b.is_nan() {
    return a.is_nan() && b.is_nan()
  }
  if a == b {
    return true
  }
  if is_strict {
    return false
  }
  // 有限值与 ±∞ 不相等（同号 ∞ 已在上面的 `a == b` 命中）
  if a.is_inf() || b.is_inf() {
    return false
  }
  let diff = if a > b { a - b } else { b - a }
  let abs_a = if a < 0.0 { -a } else { a }
  let abs_b = if b < 0.0 { -b } else { b }
  // 两侧都小于 1 时用绝对容差 1e-9；否则用相对容差（避免 0 附近过宽）
  if abs_a < 1.0 && abs_b < 1.0 {
    return diff <= 1.0e-9
  }
  let scale = if abs_a > abs_b { abs_a } else { abs_b }
  diff <= 1.0e-9 * scale
}
