///|
/// 从 `moon version` 输出解析版本号（ADR-0012 / CS-10 / BR-17）。
/// 首行形如：`moon 0.1.20261207 (454d7df 2026-12-07) <path>`。
/// 解析失败返回空串，由调用方回落为 `unknown`（不阻断主流程）。
pub fn parse_moon_version(output : String) -> String {
  for line in output.split("\n") {
    let trimmed = line.trim()
    if trimmed.is_empty() {
      continue
    }
    let tokens : Array[String] = []
    for piece in trimmed.split(" ") {
      if !piece.is_empty() {
        tokens.push(piece.to_owned())
      }
    }
    if tokens.length() >= 2 && tokens[0] == "moon" {
      let version = tokens[1]
      if version.length() > 0 && version[0] >= '0' && version[0] <= '9' {
        return version
      }
    }
    return ""
  }
  ""
}

///|
/// 解析 `node --version` 输出（`v24.18.0` → `24.18.0`）；失败返回空串。
pub fn parse_node_version(output : String) -> String {
  let trimmed = output.trim()
  if trimmed.is_empty() {
    return ""
  }
  let text = if trimmed[0] == 'v' || trimmed[0] == 'V' {
    trimmed[1:].to_owned()
  } else {
    trimmed.to_owned()
  }
  if text.is_empty() || text[0] < '0' || text[0] > '9' {
    return ""
  }
  text
}

///|
/// 选择最终写入报告/元数据的版本：显式环境变量 > 探测值 > `unknown`（ADR-0012）。
pub fn resolve_moon_version(env_override : String?, probed : String) -> String {
  match env_override {
    Some(value) => {
      let trimmed = value.trim()
      if !trimmed.is_empty() {
        return trimmed.to_owned()
      }
    }
    None => ()
  }
  if probed.is_empty() {
    "unknown"
  } else {
    probed
  }
}

///|
/// W161 / CS-166：工具自身版本的唯一来源（报告/诊断/记录/doctor 等统一引用，避免散落字面量）。
pub fn mbt_any_version() -> String {
  "0.0.1"
}
