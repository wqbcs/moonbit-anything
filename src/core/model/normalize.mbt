///|
/// 归一化管线第 1 步：CRLF → LF（docs/03-spec/verdict-rules.md VR-01）
/// 读取时也容忍 CRLF（docs/03-spec/recording-format.md RF-33）
pub fn normalize_newlines(input : String) -> String {
  input.replace_all(old="\r\n", new="\n")
}

///|
/// 归一化管线第 4 步：结尾至多保留一个换行（O(N)，不做逐字符切片拷贝）
pub fn normalize_final_newline(input : String) -> String {
  let newline = match (10).to_char() {
    Some(ch) => ch
    None => return input
  }
  let len = input.length()
  if len == 0 {
    return input
  }
  let mut end = len
  while end > 0 {
    if input.get_char(end - 1) != Some(newline) {
      break
    }
    end = end - 1
  }
  if end == len {
    return input
  }
  if end == 0 {
    return "\n"
  }
  input[:end].to_owned() + "\n"
}

///|
/// 剥离 UTF-8 BOM（RF-33：读取时容忍 BOM）
pub fn strip_bom(input : String) -> String {
  if input.length() == 0 {
    return input
  }
  if input.get_char(0) ==
    Some(
      match (0xFEFF).to_char() {
        Some(ch) => ch
        None => return input
      },
    ) {
    return input[1:].to_owned()
  }
  input
}

///|
/// 最小可用归一化：先剥 BOM，再统一 CRLF，最后收尾换行。
/// 完整管线（ANSI 剥离、路径占位符、时间戳）见 verdict-rules.md VR-01（第 7 步未实现）。
pub fn normalize_minimal(input : String) -> String {
  normalize_final_newline(normalize_newlines(strip_bom(input)))
}

///|
/// 管线第 2 步：剥离 ANSI CSI 序列（`ESC [ ... m` 等）
pub fn strip_ansi(input : String) -> String {
  let esc = match (27).to_char() {
    Some(ch) => ch
    None => return input
  }
  let chars = input.to_array()
  let out : Array[Char] = []
  let mut i = 0
  while i < chars.length() {
    if chars[i] != esc {
      out.push(chars[i])
      i = i + 1
      continue
    }
    // OSC：ESC ] ... 终止于 BEL(0x07) 或 ESC 反斜杠
    if i + 1 < chars.length() && chars[i + 1] == ']' {
      let mut j = i + 2
      while j < chars.length() {
        if chars[j].to_int() == 7 {
          j = j + 1
          break
        }
        if chars[j].to_int() == 27 &&
          j + 1 < chars.length() &&
          chars[j + 1] == '\\' {
          j = j + 2
          break
        }
        j = j + 1
      }
      i = j
      continue
    }
    // ESC [ ... 终止于 0x40..0x7E
    if i + 1 < chars.length() && chars[i + 1] == '[' {
      let mut j = i + 2
      let mut closed = false
      while j < chars.length() {
        let code = chars[j].to_int()
        if code >= 0x40 && code <= 0x7E {
          j = j + 1
          closed = true
          break
        }
        j = j + 1
      }
      i = if closed { j } else { i + 1 }
      continue
    }
    // 其它 ESC 序列：跳过 ESC 本身
    i = i + 1
  }
  String::from_array(out)
}

///|
/// 管线第 3 步：删除每行尾随空格与制表符
pub fn strip_trailing_spaces(input : String) -> String {
  let lines : Array[String] = []
  for raw in input.split(nl()) {
    let text = raw.to_owned()
    lines.push(text.trim_end(chars=" \t").to_owned())
  }
  lines.join(nl())
}

///|
/// 环境根：用于把"真实绝对路径"还原成占位符（VR-01 第 5 步）
/// 字段顺序：home, root, tmp
pub struct PathRoots(String, String, String)

///|
pub fn PathRoots::new(home : String, root : String, tmp : String) -> PathRoots {
  PathRoots(home, root, tmp)
}

///|
pub fn PathRoots::none() -> PathRoots {
  PathRoots("", "", "")
}

///|
/// W57 / VR-01 第 5 步：把占位符路径段内的分隔符统一为 `/`（跨 OS 等价），
/// 非占位符文本不改写；路径段遇到换行/引号/逗号/括号等终止符即停止。
fn path_tail_terminator(ch : Char) -> Bool {
  match ch.to_int() {
    9 | 10 | 13 | 34 | 39 | 44 | 59 | 41 | 93 | 125 | 60 | 62 => true
    _ => false
  }
}

///|
pub fn normalize_placeholder_separators(input : String) -> String {
  let placeholders : Array[String] = ["<home>", "<root>", "<tmp>"]
  let chars = input.to_array()
  let out : Array[String] = []
  let mut i = 0
  while i < chars.length() {
    let mut matched : String? = None
    for p in placeholders {
      let pc = p.to_array()
      if i + pc.length() <= chars.length() {
        let mut ok = true
        let mut k = 0
        while k < pc.length() && ok {
          if chars[i + k] != pc[k] {
            ok = false
          }
          k = k + 1
        }
        if ok {
          matched = Some(p)
        }
      }
    }
    match matched {
      Some(p) => {
        out.push(p)
        i = i + p.length()
        while i < chars.length() {
          let ch = chars[i]
          if ch == '\\' {
            out.push("/")
            i = i + 1
          } else if ch == '/' {
            out.push("/")
            i = i + 1
          } else if path_tail_terminator(ch) {
            break
          } else {
            out.push(ch.to_string())
            i = i + 1
          }
        }
      }
      None => {
        out.push(chars[i].to_string())
        i = i + 1
      }
    }
  }
  out.join("")
}

///|
/// W58 / VR-01 第 5 步：ASCII 小写化（Windows 风格根路径大小写不敏感匹配）。
fn ascii_lower_char(ch : Char) -> Char {
  if ch >= 'A' && ch <= 'Z' {
    match (ch.to_int() + 32).to_char() {
      Some(lower) => lower
      None => ch
    }
  } else {
    ch
  }
}

///|
fn is_windows_style_root(root : String) -> Bool {
  for ch in root {
    if ch == '\\' || ch == ':' {
      return true
    }
  }
  false
}

///|
/// W58 / VR-01 第 5 步：替换环境根；Windows 风格根（含 `\` 或 `:`）ASCII 大小写不敏感，
/// POSIX 根保持大小写敏感（与文件系统语义一致）。
fn replace_root_text(
  input : String,
  root : String,
  placeholder : String,
) -> String {
  if root.is_empty() || !is_windows_style_root(root) {
    return input.replace_all(old=root, new=placeholder)
  }
  let rc = root.to_array()
  let ic = input.to_array()
  let out : Array[String] = []
  let mut i = 0
  while i < ic.length() {
    let mut match_root = i + rc.length() <= ic.length()
    let mut k = 0
    while k < rc.length() && match_root {
      if ascii_lower_char(ic[i + k]) != ascii_lower_char(rc[k]) {
        match_root = false
      }
      k = k + 1
    }
    if match_root {
      out.push(placeholder)
      i = i + rc.length()
    } else {
      out.push(ic[i].to_string())
      i = i + 1
    }
  }
  out.join("")
}

///|
/// 把已知环境根替换为占位符；空串忽略。先替换较长的根，避免前缀互相覆盖。
pub fn normalize_paths_with(input : String, roots : PathRoots) -> String {
  let mut text = input
  let candidates : Array[(String, String)] = []
  if roots.0 != "" {
    candidates.push((roots.0, "<home>"))
  }
  if roots.1 != "" {
    candidates.push((roots.1, "<root>"))
  }
  if roots.2 != "" {
    candidates.push((roots.2, "<tmp>"))
  }
  // 长的优先
  candidates.sort_by(fn(a : (String, String), b : (String, String)) -> Int32 {
    if a.0.length() > b.0.length() {
      -1
    } else if a.0.length() < b.0.length() {
      1
    } else {
      0
    }
  })
  for pair in candidates {
    text = replace_root_text(text, pair.0, pair.1)
  }
  // 再处理录制里直接存的占位符写法
  let normalized = text
    .replace_all(old="$HOME", new="<home>")
    .replace_all(old="$TMP", new="<tmp>")
    .replace_all(old="$ROOT", new="<root>")
  normalize_placeholder_separators(normalized)
}

///|
/// 管线第 5 步：把机器相关的绝对路径归一为占位符（跨机器可比）
pub fn normalize_paths(input : String) -> String {
  let text = input
    .replace_all(old="$HOME", new="<home>")
    .replace_all(old="$TMP", new="<tmp>")
    .replace_all(old="$ROOT", new="<root>")
  // 常见临时目录前缀（Windows / POSIX）
  let normalized = text
    .replace_all(old="C:\\Users\\", new="<home>\\")
    .replace_all(old="/tmp/", new="<tmp>/")
    .replace_all(old="/home/", new="<home>/")
  normalize_placeholder_separators(normalized)
}

///|
/// 管线第 6 步：把 RFC3339 时间戳替换为 `<ts>`
pub fn normalize_timestamps(input : String) -> String {
  // 简化实现：识别 `YYYY-MM-DDTHH:MM:SS` 前缀并吞掉其后的 Z/时区
  let chars = input.to_array()
  let out : Array[String] = []
  let mut i = 0
  let n = chars.length()
  while i < n {
    let remaining = n - i
    let two_digits_ok = (at : Int32, lo : Char, hi : Char) => {
      chars[at] >= lo && chars[at] <= hi && chars[at + 1].is_ascii_digit()
    }
    let valid_month = remaining >= 19 &&
      two_digits_ok(i + 5, '0', '1') &&
      chars[i + 6] >= '1' &&
      chars[i + 6] <= '9' &&
      (chars[i + 5] == '0' || chars[i + 6] <= '2')
    let valid_day = remaining >= 19 &&
      two_digits_ok(i + 8, '0', '3') &&
      chars[i + 9] >= '0' &&
      chars[i + 9] <= '9'
    let valid_hour = remaining >= 19 &&
      chars[i + 11] >= '0' &&
      chars[i + 11] <= '2' &&
      chars[i + 12].is_ascii_digit()
    let date_like = remaining >= 19 &&
      valid_month &&
      valid_day &&
      valid_hour &&
      chars[i].is_ascii_digit() &&
      chars[i + 4] == '-' &&
      chars[i + 7] == '-' &&
      chars[i + 10] == 'T' &&
      chars[i + 13] == ':'
    if date_like {
      let mut j = i + 19
      // 吞掉小数秒
      if j < n && chars[j] == '.' {
        j = j + 1
        while j < n && chars[j].is_ascii_digit() {
          j = j + 1
        }
      }
      // 吞掉 Z 或 ±HH:MM
      if j < n && (chars[j] == 'Z' || chars[j] == 'z') {
        j = j + 1
      } else if j < n && (chars[j] == '+' || chars[j] == '-') {
        let mut k = j + 1
        let mut consumed = 0
        while k < n &&
              consumed < 5 &&
              (chars[k].is_ascii_digit() || chars[k] == ':') {
          k = k + 1
          consumed = consumed + 1
        }
        j = k
      }
      out.push("<ts>")
      i = j
      continue
    }
    out.push(chars[i].to_string())
    i = i + 1
  }
  let mut result = ""
  for piece in out {
    result = result + piece
  }
  result
}

///|
/// 完整管线（顺序固定，VR-01）：BOM → CRLF → ANSI → 行尾空白 → 收尾换行 → 路径 → 时间戳
pub fn normalize_pipeline(
  input : String,
  normalize_ansi_flag~ : Bool,
  normalize_paths_flag~ : Bool,
  normalize_time~ : Bool,
) -> String {
  let mut text = strip_bom(input)
  text = normalize_newlines(text)
  if normalize_ansi_flag {
    text = strip_ansi(text)
  }
  text = strip_trailing_spaces(text)
  text = normalize_final_newline(text)
  if normalize_paths_flag {
    text = normalize_paths(text)
  }
  if normalize_time {
    text = normalize_timestamps(text)
  }
  text
}

///|
/// CS-50 / RF-21：把已知环境根写回为占位符（`$HOME`/`$ROOT`/`$TMP`），长根优先（与 `normalize_paths_with` 互逆）。
pub fn placeholder_paths_with(input : String, roots : PathRoots) -> String {
  let mut text = input
  let candidates : Array[(String, String)] = []
  if roots.0 != "" {
    candidates.push((roots.0, "$HOME"))
  }
  if roots.1 != "" {
    candidates.push((roots.1, "$ROOT"))
  }
  if roots.2 != "" {
    candidates.push((roots.2, "$TMP"))
  }
  candidates.sort_by(fn(a : (String, String), b : (String, String)) -> Int32 {
    if a.0.length() > b.0.length() {
      -1
    } else if a.0.length() < b.0.length() {
      1
    } else {
      0
    }
  })
  for pair in candidates {
    text = text.replace_all(old=pair.0, new=pair.1)
  }
  text
}

///|
/// W68 / CS-73：为 `input.cwd` 做环境根 → 占位符替换，容错 Windows 根的分隔符/大小写变体
/// （根含 `:` 时额外尝试 `\`→`/` 变体，并用 `replace_root_text` 做 ASCII 大小写不敏感匹配）。
pub fn placeholder_path_with(input : String, roots : PathRoots) -> String {
  let mut text = input
  let candidates : Array[(String, String)] = []
  if roots.0 != "" {
    candidates.push((roots.0, "$HOME"))
  }
  if roots.1 != "" {
    candidates.push((roots.1, "$ROOT"))
  }
  if roots.2 != "" {
    candidates.push((roots.2, "$TMP"))
  }
  candidates.sort_by(fn(a : (String, String), b : (String, String)) -> Int32 {
    if a.0.length() > b.0.length() {
      -1
    } else if a.0.length() < b.0.length() {
      1
    } else {
      0
    }
  })
  for pair in candidates {
    text = replace_root_text(text, pair.0, pair.1)
    if pair.0.contains(":") {
      let alt = pair.0.replace_all(old="\\", new="/")
      text = replace_root_text(text, alt, pair.1)
    }
  }
  text
}

///|
/// W68 / CS-73：把录制中的 `$HOME`/`$ROOT`/`$TMP` 占位符还原为当前环境根（空根不替换）。
pub fn restore_path_placeholders(input : String, roots : PathRoots) -> String {
  let mut text = input
  if roots.0 != "" {
    text = text.replace_all(old="$HOME", new=roots.0)
  }
  if roots.1 != "" {
    text = text.replace_all(old="$ROOT", new=roots.1)
  }
  if roots.2 != "" {
    text = text.replace_all(old="$TMP", new=roots.2)
  }
  text
}

///|
/// CS-50 / RF-21：递归替换 Json 字符串中的环境根（`record` 的 expect 输出面）。
pub fn placeholder_json_paths(value : Json, roots : PathRoots) -> Json {
  match value {
    String(text) => Json::string(placeholder_paths_with(text, roots))
    Array(items) => {
      let out : Array[Json] = []
      for item in items {
        out.push(placeholder_json_paths(item, roots))
      }
      Json::array(out)
    }
    Object(map) => {
      let out : Map[String, Json] = Map([])
      for entry in map {
        out[entry.0] = placeholder_json_paths(entry.1, roots)
      }
      Json::object(out)
    }
    _ => value
  }
}

///|
/// CS-50：环境根构造（home / root / tmp，空白归一为空串）。
fn path_root_clean(value : String?) -> String {
  match value {
    Some(text) => text.trim().to_owned()
    None => ""
  }
}

///|
/// CS-50：从环境变量值构造 PathRoots（CLI 负责选择 HOME/USERPROFILE、TMPDIR/TMP/TEMP 与当前目录）。
pub fn path_roots_from_env(
  home : String?,
  root : String?,
  tmp : String?,
) -> PathRoots {
  PathRoots::new(
    path_root_clean(home),
    path_root_clean(root),
    path_root_clean(tmp),
  )
}

///|
/// VR-01 第 7 步：ASCII 大写字母转小写（单位匹配用）。
fn metric_lower(ch : Char) -> Char {
  if ch >= 'A' && ch <= 'Z' {
    match (ch.to_int() + 32).to_char() {
      Some(lower) => lower
      None => ch
    }
  } else {
    ch
  }
}

///|
/// 字母/数字/下划线：作为数字与单位边界判定。
fn metric_word_char(ch : Char) -> Bool {
  ch.is_ascii_alphabetic() || ch.is_ascii_digit() || ch == '_'
}

///|
/// VR-01 第 7 步扫描器：把 `<数字>[空格]<unit>`（unit 大小写不敏感，后接非词字符）替换为 `token`。
fn normalize_metric_unit(
  input : String,
  unit : String,
  token : String,
) -> String {
  let chars = input.to_array()
  let unit_chars = unit.to_array()
  let n = chars.length()
  let out : Array[String] = []
  let mut i = 0
  while i < n {
    if chars[i].is_ascii_digit() {
      let boundary_ok = if i == 0 {
        true
      } else {
        let prev = chars[i - 1]
        !(metric_word_char(prev) || prev == '.')
      }
      let mut j = i
      while j < n && chars[j].is_ascii_digit() {
        j = j + 1
      }
      if j < n && chars[j] == '.' {
        let mut k = j + 1
        while k < n && chars[k].is_ascii_digit() {
          k = k + 1
        }
        if k > j + 1 {
          j = k
        }
      }
      let mut unit_pos = j
      if unit_pos < n && chars[unit_pos] == ' ' {
        unit_pos = unit_pos + 1
      }
      let after = unit_pos + unit_chars.length()
      let mut match_unit = after <= n && boundary_ok
      let mut u = 0
      while u < unit_chars.length() && match_unit {
        if metric_lower(chars[unit_pos + u]) != unit_chars[u] {
          match_unit = false
        }
        u = u + 1
      }
      if match_unit && after < n && metric_word_char(chars[after]) {
        match_unit = false
      }
      if match_unit {
        out.push(token)
        i = after
        continue
      }
    }
    out.push(chars[i].to_string())
    i = i + 1
  }
  let mut result = ""
  for piece in out {
    result = result + piece
  }
  result
}

///|
/// VR-01 第 7 步：耗时数字（`12.5ms` / `7 ms`）→ `<ms>`。
pub fn normalize_elapsed_numbers(input : String) -> String {
  normalize_metric_unit(input, "ms", "<ms>")
}

///|
/// VR-01 第 7 步：内存数字（`64MB` / `128 mb`）→ `<mb>`。
pub fn normalize_memory_numbers(input : String) -> String {
  normalize_metric_unit(input, "mb", "<mb>")
}

///|
/// VR-01 第 7 步入口：按 header 声明开关依次归一味耗时与内存数字。
pub fn normalize_metric_numbers(
  input : String,
  elapsed~ : Bool,
  memory~ : Bool,
) -> String {
  let mut text = input
  if elapsed {
    text = normalize_elapsed_numbers(text)
  }
  if memory {
    text = normalize_memory_numbers(text)
  }
  text
}
