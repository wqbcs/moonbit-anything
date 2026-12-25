///|
/// 裁决（docs/03-spec/verdict-rules.md VR-13/VR-14/VR-18/VR-30）
pub(all) enum Verdict {
  Pass
  Fail
  Error
}

///|
pub fn Verdict::to_string(self : Verdict) -> String {
  match self {
    Pass => "pass"
    Fail => "fail"
    Error => "error"
  }
}

///|
/// VR-18：解析/IO 失败优先于一切（`format_ok = false` → error）。
/// VR-13：**无未豁免差异** 且 build 与 test 通过才 pass。
/// 入参 `diffs` 必须是"已剔除豁免项"的差异集合：豁免逻辑在 judge 层完成，
/// 本函数不判断某条差异能否豁免（VR-14 的不可豁免性同样由 judge 层保证）。
pub fn decide(
  diffs : Array[DiffKind],
  build_ok : Bool,
  tests_ok : Bool,
  format_ok : Bool,
) -> Verdict {
  if !format_ok {
    return Error
  }
  if !build_ok || !tests_ok {
    return Fail
  }
  if diffs.length() > 0 {
    return Fail
  }
  Pass
}

///|
/// VR-29：多 target 聚合取最差（error > fail > pass）
pub fn worst(a : Verdict, b : Verdict) -> Verdict {
  match (a, b) {
    (Error, _) | (_, Error) => Error
    (Fail, _) | (_, Fail) => Fail
    _ => Pass
  }
}
