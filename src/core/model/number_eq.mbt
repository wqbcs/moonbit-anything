///|
/// 浮点比较（docs/03-spec/verdict-rules.md VR-23 / VR-34 / CS-42）
/// - `strict`：按 IEEE754 值比较（-0 与 0 视为相等，NaN 只与 NaN 相等）
/// - 非 strict：两侧绝对值都 < 1 时用绝对容差；否则用相对容差（基准取两者绝对值较大者）；
///   容差缺省 1e-9，可由 `--float-tolerance` 覆盖。
pub fn numbers_equal(
  a : Double,
  b : Double,
  strict? : Bool,
  tolerance? : Double,
) -> Bool {
  let is_strict = match strict {
    Some(flag) => flag
    None => false
  }
  let tol = match tolerance {
    Some(value) => value
    None => 1.0e-9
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
  // 两侧都小于 1 时用绝对容差；否则用相对容差（避免 0 附近过宽）
  if abs_a < 1.0 && abs_b < 1.0 {
    return diff <= tol
  }
  let scale = if abs_a > abs_b { abs_a } else { abs_b }
  diff <= tol * scale
}

///|
/// CS-42：解析 `--float-tolerance <n>`（缺省 1e-9；必须有限正数，否则 `Usage` 2）。
/// 用 JSON 数字语法解析（`1e-9` / `0.01` / `1.5`；不接受 `nan`/`inf`/空串）。
pub fn resolve_float_tolerance(raw : String?) -> Double raise EngineError {
  match raw {
    None => 1.0e-9
    Some(text) => {
      let parsed = @json.parse(text.trim()) catch {
        _ => raise error_usage("--float-tolerance 需要正数（如 1e-9）")
      }
      let value : Double = match parsed {
        Number(v, ..) => v
        _ => raise error_usage("--float-tolerance 需要正数（如 1e-9）")
      }
      if !(value > 0.0) || value.is_inf() || value.is_nan() {
        raise error_usage("--float-tolerance 需要正数（如 1e-9）")
      }
      value
    }
  }
}
