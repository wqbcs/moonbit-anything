///|
/// 报告计数（docs/01-product/cli-surface.md CS-05 / docs/03-spec/verdict-rules.md VR-31）
/// 字段顺序：cases, matched, diff, skipped, fallback
pub struct Counts(Int32, Int32, Int32, Int32, Int32)

///|
pub fn Counts::new(
  cases : Int32,
  matched : Int32,
  diff : Int32,
  skipped : Int32,
  fallback : Int32,
) -> Counts {
  Counts(cases, matched, diff, skipped, fallback)
}

///|
/// 恒等式：cases = matched + diff + skipped，且 fallback ≤ matched。
/// 违反即视为实现缺陷（VR-31），调用方必须升级为 verdict=error。
pub fn Counts::is_consistent(self : Counts) -> Bool {
  if self.0 < 0 || self.1 < 0 || self.2 < 0 || self.3 < 0 || self.4 < 0 {
    return false
  }
  self.0 == self.1 + self.2 + self.3 && self.4 <= self.1
}

///|
pub fn Counts::cases(self : Counts) -> Int32 {
  self.0
}

///|
pub fn Counts::matched(self : Counts) -> Int32 {
  self.1
}

///|
pub fn Counts::diff(self : Counts) -> Int32 {
  self.2
}

///|
pub fn Counts::skipped(self : Counts) -> Int32 {
  self.3
}

///|
pub fn Counts::fallback(self : Counts) -> Int32 {
  self.4
}
