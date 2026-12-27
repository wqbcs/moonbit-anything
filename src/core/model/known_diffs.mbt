///|
/// 解析 `known-diffs.jsonl`（docs/03-spec/verdict-rules.md VR-09…VR-12）。
/// 返回 (可豁免条目, 跳过项)。空行与注释（以 `#` 开头）忽略。
pub fn parse_known_diffs(
  text : String,
) -> (Array[Exemption], Array[(String, String)]) raise EngineError {
  let exemptions : Array[Exemption] = []
  let skips : Array[(String, String)] = []
  let mut line_no = 0
  for raw in strip_bom(text).split("\n") {
    line_no += 1
    let at = "第 \{line_no} 行: "
    let line = raw.to_owned().trim()
    if line.is_empty() || line.has_prefix("#") {
      continue
    }
    let json = @json.parse(line.clamped_view()) catch {
      _ =>
        raise error_invalid_format(
          "known-diffs",
          at + "不是合法 JSON: " + line.to_owned(),
        )
    }
    let obj = match json {
      Object(map) => map
      _ =>
        raise error_invalid_format("known-diffs", at + "每行必须是对象")
    }
    let case_id = match obj.get("case_id") {
      Some(value) =>
        match value {
          String(text) => text
          _ =>
            raise error_invalid_format(
              "known-diffs",
              at + "case_id 必须是字符串",
            )
        }
      None => raise error_invalid_format("known-diffs", at + "缺少 case_id")
    }
    let reason = match obj.get("reason") {
      Some(value) =>
        match value {
          String(text) => text
          _ =>
            raise error_invalid_format(
              "known-diffs",
              at + "reason 必须是字符串",
            )
        }
      None => ""
    }
    let skip = match obj.get("skip") {
      Some(value) =>
        match value {
          True => true
          _ => false
        }
      None => false
    }
    if skip {
      skips.push((case_id, reason))
      continue
    }
    let kind_text = match obj.get("kind") {
      Some(value) =>
        match value {
          String(text) => text
          _ =>
            raise error_invalid_format(
              "known-diffs",
              at + "kind 必须是字符串",
            )
        }
      None => raise error_invalid_format("known-diffs", at + "缺少 kind")
    }
    let kind = match DiffKind::parse(kind_text) {
      Some(kind) => kind
      None =>
        raise error_invalid_format(
          "known-diffs",
          at + "未知 kind: \{kind_text}",
        )
    }
    let reviewer = match obj.get("reviewer") {
      Some(value) =>
        match value {
          String(text) => text
          _ =>
            raise error_invalid_format(
              "known-diffs",
              at + "reviewer 必须是字符串",
            )
        }
      None =>
        raise error_invalid_format(
          "known-diffs",
          at + "缺少 reviewer（VR-11）",
        )
    }
    exemptions.push(Exemption::new(case_id, kind, reason, reviewer))
  }
  (exemptions, skips)
}
