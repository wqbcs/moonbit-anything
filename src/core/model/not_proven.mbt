///|
/// `not_proven` 的四维度（docs/03-spec/verdict-rules.md VR-26/VR-27、cli-surface.md CS-07）
/// 字段顺序：error_covered, error_total, dimensions, surfaces, fuzz_ran
pub struct NotProven(Int32, Int32, Array[String], Array[String], Bool)

///|
pub fn NotProven::new(
  error_covered : Int32,
  error_total : Int32,
  dimensions : Array[String],
  surfaces : Array[String],
  fuzz_ran : Bool,
) -> NotProven {
  NotProven(error_covered, error_total, dimensions, surfaces, fuzz_ran)
}

///|
fn join_or_unknown(items : Array[String]) -> String {
  if items.length() == 0 {
    return "无法计算（无数据）"
  }
  let mut out = ""
  let mut first = true
  for item in items {
    if !first {
      out = out + "、"
    }
    out = out + item
    first = false
  }
  out
}

///|
/// 生成必含四维度的行（VR-26）。顺序固定：错误分支 / 输入维度 / 观测面 / 新输入探测。
pub fn NotProven::lines(self : NotProven) -> Array[String] {
  let result : Array[String] = []
  let error_line = if self.1 == 0 {
    "错误分支：无法计算（录制未标注错误类型）"
  } else if self.0 >= self.1 {
    "错误分支：无（全部覆盖）"
  } else {
    "错误分支未覆盖 (\{self.1 - self.0}/\{self.1})"
  }
  result.push(error_line)
  result.push("未覆盖输入维度：" + join_or_unknown(self.2))
  result.push("未校验观测面：" + join_or_unknown(self.3))
  result.push(
    if self.4 {
      "新输入探测：已运行"
    } else {
      "新输入探测：未做"
    },
  )
  result
}
