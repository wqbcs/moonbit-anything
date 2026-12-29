///|
/// 一条敏感信息命中：字段顺序 rule, sample
pub struct SecretFinding(String, String)

///|
pub fn SecretFinding::rule(self : SecretFinding) -> String {
  self.0
}

///|
pub fn SecretFinding::sample(self : SecretFinding) -> String {
  self.1
}

///|
fn finding(rule : String, sample : String) -> SecretFinding {
  SecretFinding(rule, sample)
}

///|
fn is_upper_alnum(ch : Char) -> Bool {
  (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9')
}

///|
fn is_hex_lower(ch : Char) -> Bool {
  (ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f')
}

///|
fn prefix_is(text : String, start : Int32, needle : String) -> Bool {
  if start + needle.length() > text.length() {
    return false
  }
  text[start:start + needle.length()].to_owned() == needle
}

///|
fn is_ident_char(ch : Char) -> Bool {
  ch.is_ascii_alphabetic() || ch.is_ascii_digit() || ch == '_'
}

///|
/// 扫描疑似密钥（RF-23）。只做**高精度**匹配，宁漏勿误：
/// - PEM 私钥头
/// - `sk-` 前缀的长 token（OpenAI 风格）
/// - `AKIA` + 16 位大写字母数字（AWS access key）
/// - `ghp_` 前缀（GitHub token）
/// - 连续 40 位小写十六进制（常见哈希/密钥）
pub fn scan_secrets(text : String) -> Array[SecretFinding] {
  let findings : Array[SecretFinding] = []
  if text =~ re"-----BEGIN [A-Z ]*PRIVATE KEY-----" {
    findings.push(finding("private-key", "-----BEGIN ... PRIVATE KEY-----"))
  }
  let chars = text.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n {
    // 左边界：前缀前不能紧跟标识符字符（避免 `task-…` 里的 `sk-` 误报）
    if i > 0 && is_ident_char(chars[i - 1]) {
      i = i + 1
      continue
    }
    // sk- 开头
    if prefix_is(text, i, "sk-") {
      let mut j = i + 3
      while j < n &&
            (
              (chars[j].is_ascii_alphabetic() || chars[j].is_ascii_digit()) ||
              chars[j] == '-' ||
              chars[j] == '_'
            ) {
        j = j + 1
      }
      if j - i >= 20 {
        findings.push(finding("openai-key", text[i:j].to_owned()))
      }
      i = j
      continue
    }
    // AKIA 开头
    if prefix_is(text, i, "AKIA") {
      let mut j = i + 4
      let mut ok = true
      while j < n && j - i < 20 {
        if !is_upper_alnum(chars[j]) {
          ok = false
          break
        }
        j = j + 1
      }
      if ok && j - i == 20 {
        findings.push(finding("aws-access-key", text[i:j].to_owned()))
      }
      i = j
      continue
    }
    // GitHub token 前缀：ghp_ / gho_ / ghu_ / ghs_ / ghr_（4 字符），github_pat_（11 字符）
    let gh_prefix = if prefix_is(text, i, "github_pat_") {
      11
    } else if prefix_is(text, i, "ghp_") ||
      prefix_is(text, i, "gho_") ||
      prefix_is(text, i, "ghu_") ||
      prefix_is(text, i, "ghs_") ||
      prefix_is(text, i, "ghr_") {
      4
    } else {
      0
    }
    if gh_prefix > 0 {
      let mut j = i + gh_prefix
      while j < n && is_ident_char(chars[j]) {
        j = j + 1
      }
      if j - i >= 40 {
        findings.push(finding("github-token", text[i:j].to_owned()))
      }
      i = j
      continue
    }
    // 40 位小写十六进制
    if is_hex_lower(chars[i]) {
      let mut j = i
      while j < n && is_hex_lower(chars[j]) {
        j = j + 1
      }
      if j - i >= 40 &&
        (
          j == n ||
          !(chars[j].is_ascii_alphabetic() || chars[j].is_ascii_digit())
        ) {
        // 只保留前 40 位作为 sample，避免把整段 base64 打印出来
        let sample_end = if j - i > 40 { i + 40 } else { j }
        findings.push(finding("hex-40", text[i:sample_end].to_owned()))
      }
      i = j
      continue
    }
    i = i + 1
  }
  findings
}
