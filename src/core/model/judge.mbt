///|
/// 裁决结果：字段顺序 verdict, remaining, warning
pub struct JudgeOutcome(Verdict, Array[CaseDiff], Bool)

///|
pub fn JudgeOutcome::new(
  verdict : Verdict,
  remaining : Array[CaseDiff],
  warning : Bool,
) -> JudgeOutcome {
  JudgeOutcome(verdict, remaining, warning)
}

///|
pub fn JudgeOutcome::verdict(self : JudgeOutcome) -> Verdict {
  self.0
}

///|
pub fn JudgeOutcome::remaining(self : JudgeOutcome) -> Array[CaseDiff] {
  self.1
}

///|
/// VR-12 的告警位（豁免面过大）
pub fn JudgeOutcome::warning(self : JudgeOutcome) -> Bool {
  self.2
}

///|
/// 组装层：先应用豁免（VR-09…VR-14），再用剩余差异裁决（VR-13/VR-18/VR-30）。
/// 顺序不可交换：先豁免后裁决，才能让"不可豁免的硬失败"落在 remaining 里。
pub fn judge(
  diffs : Array[CaseDiff],
  exemptions : Array[Exemption],
  accepted_count : Int32,
  build_ok : Bool,
  tests_ok : Bool,
  format_ok : Bool,
) -> JudgeOutcome raise EngineError {
  let result = apply_exemptions(diffs, exemptions, accepted_count)
  let remaining = result.remaining()
  let kinds : Array[DiffKind] = []
  for diff in remaining {
    kinds.push(diff.kind())
  }
  let verdict = decide(kinds, build_ok, tests_ok, format_ok)
  JudgeOutcome::new(verdict, remaining, result.ratio_warning())
}
