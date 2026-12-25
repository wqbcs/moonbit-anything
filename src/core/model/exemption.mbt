///|
/// 已知差异条目（docs/03-spec/verdict-rules.md VR-09）
/// 字段顺序：case_id, kind, reason, reviewer
pub struct Exemption(String, DiffKind, String, String)

///|
pub fn Exemption::new(
  case_id : String,
  kind : DiffKind,
  reason : String,
  reviewer : String,
) -> Exemption raise EngineError {
  if reviewer.trim().is_empty() {
    raise error_invalid_format(
      "known-diffs", "缺少 reviewer，豁免无效（VR-11）",
    )
  }
  if reason.trim().is_empty() {
    raise error_invalid_format(
      "known-diffs", "缺少 reason，豁免无效（VR-09）",
    )
  }
  Exemption(case_id, kind, reason, reviewer)
}

///|
pub fn Exemption::case_id(self : Exemption) -> String {
  self.0
}

///|
pub fn Exemption::kind(self : Exemption) -> DiffKind {
  self.1
}

///|
pub fn Exemption::reason(self : Exemption) -> String {
  self.2
}

///|
pub fn Exemption::reviewer(self : Exemption) -> String {
  self.3
}

///|
/// 豁免结果：字段顺序 remaining（未豁免差异）, exempted（已豁免差异）, ratio_warning（VR-12）
pub struct ExemptionResult(Array[CaseDiff], Array[CaseDiff], Bool)

///|
pub fn ExemptionResult::new(
  remaining : Array[CaseDiff],
  exempted : Array[CaseDiff],
  ratio_warning : Bool,
) -> ExemptionResult {
  ExemptionResult(remaining, exempted, ratio_warning)
}

///|
pub fn ExemptionResult::remaining(self : ExemptionResult) -> Array[CaseDiff] {
  self.0
}

///|
pub fn ExemptionResult::exempted(self : ExemptionResult) -> Array[CaseDiff] {
  self.1
}

///|
pub fn ExemptionResult::ratio_warning(self : ExemptionResult) -> Bool {
  self.2
}

///|
fn find_exemption(
  exemptions : Array[Exemption],
  case_id : String,
  kind : DiffKind,
) -> Exemption? {
  for item in exemptions {
    if item.case_id() == case_id && item.kind().to_string() == kind.to_string() {
      return Some(item)
    }
  }
  None
}

///|
/// 应用豁免（VR-09…VR-12）：
/// - `accepted_count` 必须等于豁免条目数（VR-10，防静默扩大豁免面）
/// - 硬失败 kind 不可豁免（VR-14）
/// - 豁免比例 > 20% 时置 ratio_warning（VR-12）
pub fn apply_exemptions(
  diffs : Array[CaseDiff],
  exemptions : Array[Exemption],
  accepted_count : Int32,
) -> ExemptionResult raise EngineError {
  if accepted_count != exemptions.length() {
    raise error_invalid_format(
      "known-diffs", "--accept-known-diffs 计数与豁免条目数不一致（VR-10）",
    )
  }
  let remaining : Array[CaseDiff] = []
  let exempted : Array[CaseDiff] = []
  for diff in diffs {
    let kind = diff.kind()
    if kind.is_hard_failure() {
      remaining.push(diff)
      continue
    }
    match find_exemption(exemptions, diff.case_id(), kind) {
      Some(_) => exempted.push(diff)
      None => remaining.push(diff)
    }
  }
  let total = diffs.length()
  let warning = if total == 0 {
    false
  } else {
    exempted.length() * 100 > total * 20
  }
  ExemptionResult(remaining, exempted, warning)
}
