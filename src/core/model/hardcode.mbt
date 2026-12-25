///|
/// 常见"噪音"字符串：出现在任何 HTTP/文本处理代码里都不奇怪，不能当作硬编码证据。
fn is_common_noise(text : String) -> Bool {
  let noise : Array[String] = [
    "application/json", "application/xml", "text/plain", "text/html", "utf-8", "content-type",
    "localhost",
  ]
  noise.contains(text)
}

///|
/// 反造假：从录制中提取"可疑字面量"（docs/03-spec/verdict-rules.md VR-19）
/// 只取长度 ≥ 8 的字符串值；数字暂不纳入（需 AST 才能区分字面量与计算结果）。
fn collect_from_json(value : Json, out : Array[String]) -> Unit {
  match value {
    String(text) =>
      if text.length() >= 8 && !out.contains(text) && !is_common_noise(text) {
        out.push(text)
      }
    Array(items) =>
      for item in items {
        collect_from_json(item, out)
      }
    Object(map) =>
      for entry in map {
        collect_from_json(entry.1, out)
      }
    _ => ()
  }
}

///|
/// 提取录制中出现的全部可疑字面量（不含 header 行）
pub fn collect_literals(
  expected : Array[String],
) -> Array[String] raise EngineError {
  let out : Array[String] = []
  let mut index = 1
  while index < expected.length() {
    let json = @json.parse(expected[index].clamped_view()) catch {
      _ => raise error_invalid_format("action", "不是合法 JSON")
    }
    match json {
      Object(map) =>
        match map.get("expect") {
          Some(expect) => collect_from_json(expect, out)
          None => ()
        }
      _ => ()
    }
    index = index + 1
  }
  out
}

///|
/// 端口源码命中的可疑字面量数量
pub fn count_hits(source : String, literals : Array[String]) -> Int32 {
  let mut hits = 0
  for literal in literals {
    if source.contains(literal) {
      hits = hits + 1
    }
  }
  hits
}

///|
/// VR-19：源码中出现 ≥3 个录制字面量即判为"疑似硬编码"。
/// 这是**启发式**：命中不等于确定造假，报告必须用 `suspected-hardcode` 而非确定差异。
pub fn is_suspected_hardcode(
  source : String,
  expected : Array[String],
) -> Bool raise EngineError {
  let literals = collect_literals(expected)
  count_hits(source, literals) >= 3
}

///|
/// 一条命中明细：字段顺序 literal, count
pub struct HardcodeHit(String, Int32)

///|
pub fn HardcodeHit::literal(self : HardcodeHit) -> String {
  self.0
}

///|
pub fn HardcodeHit::count(self : HardcodeHit) -> Int32 {
  self.1
}

///|
pub fn HardcodeHit::new(literal : String, count : Int32) -> HardcodeHit {
  HardcodeHit(literal, count)
}

///|
fn count_occurrences(source : String, needle : String) -> Int32 {
  if needle.length() == 0 {
    return 0
  }
  let mut count = 0
  let mut rest = source
  while rest.length() > 0 {
    let index = rest.find(needle)
    match index {
      Some(position) => {
        count = count + 1
        let next = position + needle.length()
        rest = rest[next:].to_owned()
      }
      None => break
    }
  }
  count
}

///|
/// 命中明细（VR-19 的可复核证据）：只返回在源码中出现过的字面量及其出现次数。
pub fn scan_hits(
  source : String,
  expected : Array[String],
) -> Array[HardcodeHit] raise EngineError {
  let literals = collect_literals(expected)
  let hits : Array[HardcodeHit] = []
  for literal in literals {
    let count = count_occurrences(source, literal)
    if count > 0 {
      hits.push(HardcodeHit::new(literal, count))
    }
  }
  hits
}
