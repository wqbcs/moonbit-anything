///|
/// 一条用例级差异：字段顺序 case_id, kind, fields
pub struct CaseDiff(String, DiffKind, Array[FieldDiff])

///|
pub fn CaseDiff::new(
  case_id : String,
  kind : DiffKind,
  fields : Array[FieldDiff],
) -> CaseDiff {
  CaseDiff(case_id, kind, fields)
}

///|
pub fn CaseDiff::case_id(self : CaseDiff) -> String {
  self.0
}

///|
pub fn CaseDiff::kind(self : CaseDiff) -> DiffKind {
  self.1
}

///|
pub fn CaseDiff::fields(self : CaseDiff) -> Array[FieldDiff] {
  self.2
}

///|

///|
/// 空流判定：Json 字符串为空即视为"没有输出"
fn is_empty_stream(value : Json) -> Bool {
  match value {
    String(text) => text.is_empty()
    Null => true
    _ => false
  }
}

///|
fn action_json(line : String) -> Json raise EngineError {
  @json.parse(line.clamped_view()) catch {
    _ => raise error_invalid_format("action", "不是合法 JSON")
  }
}

///|
fn action_expect_of(value : Json) -> Json raise EngineError {
  match value {
    Object(map) =>
      match map.get("expect") {
        Some(expect) => expect
        None => raise error_invalid_format("action", "缺少 expect")
      }
    _ =>
      raise error_invalid_format("action", "每条动作必须是 JSON 对象")
  }
}

///|
pub fn tail(lines : Array[String]) -> Array[String] {
  let out : Array[String] = []
  let mut i = 1
  while i < lines.length() {
    out.push(lines[i])
    i = i + 1
  }
  out
}

///|
/// 校验 target=native 时 expect 中不得出现除 `$undefined` 外的哨兵（RF-30）
fn check_native_sentinels(
  value : Json,
  target : String,
) -> Unit raise EngineError {
  if target != "native" {
    return
  }
  let sentinel = Sentinel::classify(value)
  if !sentinel.allowed_on_native() {
    raise error_invalid_format(
      "expect",
      "native target 不允许哨兵 \{sentinel.to_string()}（RF-30）",
    )
  }
  match value {
    Array(items) =>
      for item in items {
        check_native_sentinels(item, target)
      }
    Object(map) =>
      for entry in map {
        check_native_sentinels(entry.1, target)
      }
    _ => ()
  }
}

///|
/// 按 expect 的键路由差异类型（VR-05：一条用例允许多个 kind）

///|
/// VR-01 第 8 步：丢弃易变 HTTP 头（date/etag/set-cookie/server/content-length）
fn volatile_header(name : String) -> Bool {
  let lower = name.to_lower()
  lower == "date" ||
  lower == "etag" ||
  lower == "set-cookie" ||
  lower == "server" ||
  lower == "content-length"
}

///|
fn normalize_headers(value : Json) -> Json {
  match value {
    Object(map) => {
      let kept : Map[String, Json] = Map([])
      for entry in map {
        if !volatile_header(entry.0) {
          kept[entry.0] = entry.1
        }
      }
      Json::object(kept)
    }
    _ => value
  }
}

///|
fn kind_of_key(key : String) -> DiffKind {
  match key {
    "exit" => Exit
    "stdout" => Stdout
    "stderr" => Stderr
    "status" => HttpStatus
    "headers" => HttpHeader
    "files" => Files
    _ => BodyField
  }
}

///|
fn compare_scalar_text(
  expected : Json,
  actual : Json,
  strict : Bool,
  normalize_time : Bool,
  normalize_elapsed : Bool,
  normalize_memory : Bool,
  roots : PathRoots,
) -> Bool {
  match (expected, actual) {
    (String(a), String(b)) =>
      if strict {
        // VR-03 / CS-50：strict 关闭 1–4/6–10，但保留第 5 步（路径占位符还原）
        normalize_paths_with(a, roots) == normalize_paths_with(b, roots)
      } else {
        // 非 strict：走完整管线（ANSI/路径/行尾空白都归一；时间戳留给声明了 time 的场景）
        let left = normalize_metric_numbers(
          normalize_paths_with(
            normalize_pipeline(
              a,
              normalize_ansi_flag=true,
              normalize_paths_flag=false,
              normalize_time~,
            ),
            roots,
          ),
          elapsed=normalize_elapsed,
          memory=normalize_memory,
        )
        let right = normalize_metric_numbers(
          normalize_paths_with(
            normalize_pipeline(
              b,
              normalize_ansi_flag=true,
              normalize_paths_flag=false,
              normalize_time~,
            ),
            roots,
          ),
          elapsed=normalize_elapsed,
          memory=normalize_memory,
        )
        left == right
      }
    _ => expected.stringify() == actual.stringify()
  }
}

///|
/// VR-07（M1 冻结映射）：错误类别名归一（源/目标语言名 → 类别）。
fn error_category_name(name : String) -> String {
  match name {
    "TypeError" | "InvalidArgument" => "InvalidArgument"
    "RangeError" | "OutOfRange" => "OutOfRange"
    "SyntaxError" | "ParseError" => "ParseError"
    _ => "External"
  }
}

///|
/// W49 / VR-08：错误消息的首个断言片段 = 首个非空白行，去首尾空白并把内部连续空白折叠为单空格。
fn first_assertion_segment(message : String) -> String {
  let mut line_text = ""
  for raw in message.split("\n") {
    let line = raw.trim()
    if !line.is_empty() {
      line_text = line.to_owned()
      break
    }
  }
  if line_text.is_empty() {
    return ""
  }
  let chars : Array[Char] = []
  let mut pending_space = false
  for ch in line_text {
    if ch == ' ' || ch == '\t' || ch == '\r' {
      if chars.length() > 0 {
        pending_space = true
      }
    } else {
      if pending_space {
        chars.push(' ')
        pending_space = false
      }
      chars.push(ch)
    }
  }
  String::from_array(chars)
}

///|
/// W45 / VR-06/07/08：错误比较签名（类别映射；非 strict 忽略 message；strict 比首个断言片段）。
fn error_signature(value : Json, strict : Bool) -> String {
  match value {
    String(name) => error_category_name(name)
    Object(map) => {
      let keys : Array[String] = []
      for entry in map {
        keys.push(entry.0)
      }
      keys.sort()
      let out = StringBuilder()
      for key in keys {
        if !strict && key == "message" {
          continue
        }
        let field_value = match map.get(key) {
          Some(v) => v
          None => Json::null()
        }
        let rendered = if key == "type" || key == "name" || key == "category" {
          match field_value {
            String(name) => error_category_name(name)
            _ => field_value.stringify()
          }
        } else if key == "message" && strict {
          match field_value {
            String(text) =>
              Json::string(first_assertion_segment(text)).stringify()
            _ => field_value.stringify()
          }
        } else {
          field_value.stringify()
        }
        out.write_string(key)
        out.write_string("=")
        out.write_string(rendered)
        out.write_string(";")
      }
      out.to_string()
    }
    _ => value.stringify()
  }
}

///|

///|
/// W227 / CS-214 / VR-24：递归把 JSON 字符串叶子（含对象键）规范化为 NFC。
fn unicode_nfc_json(value : Json) -> Json {
  match value {
    String(text) => Json::string(unicode_nfc(text))
    Array(items) => {
      let out : Array[Json] = []
      for item in items {
        out.push(unicode_nfc_json(item))
      }
      Json::array(out)
    }
    Object(map) => {
      let out : Map[String, Json] = Map([])
      for entry in map {
        out[unicode_nfc(entry.0)] = unicode_nfc_json(entry.1)
      }
      Json::object(out)
    }
    _ => value
  }
}

///|
/// 比较一个 expect 对象，按 kind 聚合字段差异。
fn compare_expect(
  expected : Json,
  actual : Json,
  strict : Bool,
  normalize_time : Bool,
  normalize_unicode : Bool,
  normalize_elapsed : Bool,
  normalize_memory : Bool,
  roots : PathRoots,
  tolerance : Double,
) -> Array[CaseDiff] {
  let expected = if normalize_unicode {
    unicode_nfc_json(expected)
  } else {
    expected
  }
  let actual = if normalize_unicode { unicode_nfc_json(actual) } else { actual }
  let out : Array[CaseDiff] = []
  let expected_obj = match expected {
    Object(map) => map
    _ => Map([])
  }
  let actual_obj = match actual {
    Object(map) => map
    _ => Map([])
  }
  // RF-34 / VR-37：expect.error 语义优先——存在性/取值不同直接产出 error / error-missing 单条，
  // 不再比较其它键；两侧 error 相同（或都无）时才继续逐键比较（error 与 exit 可共存）。
  match (expected_obj.get("error"), actual_obj.get("error")) {
    (Some(left), Some(right)) =>
      if error_signature(left, strict) != error_signature(right, strict) {
        let fields : Array[FieldDiff] = [
          FieldDiff::new("$.error", left.stringify(), right.stringify()),
        ]
        out.push(CaseDiff::new("", Error, fields))
        return out
      }
    (Some(left), None) => {
      let fields : Array[FieldDiff] = [
        FieldDiff::new("$.error", left.stringify(), "<absent>"),
      ]
      out.push(CaseDiff::new("", ErrorMissing, fields))
      return out
    }
    (None, Some(right)) => {
      let fields : Array[FieldDiff] = [
        FieldDiff::new("$.error", "<absent>", right.stringify()),
      ]
      out.push(CaseDiff::new("", Error, fields))
      return out
    }
    (None, None) => ()
  }
  // 固定顺序遍历 kind，便于报告稳定（VR-05）
  let ordered : Array[(String, DiffKind)] = [
    ("exit", Exit),
    ("stdout", Stdout),
    ("stderr", Stderr),
    ("status", HttpStatus),
    ("headers", HttpHeader),
    ("files", Files),
  ]
  for pair in ordered {
    let key = pair.0
    let kind = pair.1
    let expected_value = expected_obj.get(key)
    let actual_value = actual_obj.get(key)
    let fields : Array[FieldDiff] = []
    match (expected_value, actual_value) {
      (Some(left), Some(right)) => {
        let kind_name = kind.to_string()
        if (kind_name == "stdout" || kind_name == "stderr") &&
          is_empty_stream(left) &&
          is_empty_stream(right) {
          // 空流的各种表示（""/null）互相等价
          continue
        }
        if kind_name == "stdout" || kind_name == "stderr" {
          if !compare_scalar_text(
              left, right, strict, normalize_time, normalize_elapsed, normalize_memory,
              roots,
            ) {
            fields.push(
              FieldDiff::new("$." + key, left.stringify(), right.stringify()),
            )
          }
        } else {
          // strict 下不丢弃易变头（RF-19/VR-03）
          let normalize_header_flags = !strict
          let compare_left = if normalize_header_flags &&
            (kind_name == "http-header" || key == "headers") {
            normalize_headers(left)
          } else {
            left
          }
          let compare_right = if normalize_header_flags &&
            (kind_name == "http-header" || key == "headers") {
            normalize_headers(right)
          } else {
            right
          }
          for
            field in compare_json(
              compare_left,
              compare_right,
              strict~,
              tolerance~,
              roots~,
              elapsed=normalize_elapsed,
              memory=normalize_memory,
            ) {
            fields.push(field)
          }
        }
      }
      (Some(left), None) =>
        // 流字段"缺失"与"空串"等价（driver 总是写 stderr:""，录制里可能省略）
        if !is_empty_stream(left) {
          fields.push(FieldDiff::new("$." + key, left.stringify(), "<absent>"))
        }
      (None, Some(right)) =>
        if !is_empty_stream(right) {
          fields.push(FieldDiff::new("$." + key, "<absent>", right.stringify()))
        }
      (None, None) => ()
    }
    if fields.length() > 0 {
      out.push(CaseDiff::new("", kind, fields))
    }
  }
  // 其余键统一走 body-field（JSON 结构比较）
  let others : Array[FieldDiff] = []
  for entry in expected_obj {
    let key = entry.0
    if kind_of_key(key).to_string() == "body-field" && key != "error" {
      match actual_obj.get(key) {
        Some(actual_value) =>
          for
            field in compare_json_at(
              "$." + key,
              entry.1,
              actual_value,
              strict~,
              tolerance~,
              roots~,
              elapsed=normalize_elapsed,
              memory=normalize_memory,
            ) {
            others.push(field)
          }
        None =>
          others.push(
            FieldDiff::new("$." + key, entry.1.stringify(), "<absent>"),
          )
      }
    }
  }
  for entry in actual_obj {
    let key = entry.0
    let is_special = kind_of_key(key).to_string() != "body-field"
    if !is_special && expected_obj.get(key) is None && key != "error" {
      others.push(FieldDiff::new("$." + key, "<absent>", entry.1.stringify()))
    }
  }
  if others.length() > 0 {
    out.push(CaseDiff::new("", BodyField, others))
  }
  out
}

///|
/// 比较两份录制（纯函数）。约定：同 unit、同 target；两侧动作都必须通过
/// `parse_actions` 的校验（RF-03/10/11/12），再由 `compare_expect` 产生差异。
pub fn diff_recordings(
  expected : Array[String],
  observed : Array[String],
  roots? : PathRoots,
  strict? : Bool,
  tolerance? : Double,
  validate_handles? : Bool,
) -> Array[CaseDiff] raise EngineError {
  if expected.length() == 0 || observed.length() == 0 {
    raise error_invalid_format("recording", "录制不能为空")
  }
  let is_strict = match strict {
    Some(flag) => flag
    None => false
  }
  let tol = match tolerance {
    Some(value) => value
    None => 1.0e-9
  }
  let path_roots = match roots {
    Some(value) => value
    None => PathRoots::none()
  }
  let check_handles = match validate_handles {
    Some(flag) => flag
    None => true
  }
  let expected_header = parse_header(expected[0])
  let observed_header = parse_header(observed[0])
  // W227 / CS-214 / VR-24：声明 unicode-normalization 时启用 NFC 归一化
  let normalize_unicode = expected_header.has_nondeterminism(
      "unicode-normalization",
    ) ||
    observed_header.has_nondeterminism("unicode-normalization")
  if expected_header.unit() != observed_header.unit() {
    raise error_invalid_format("recording", "unit 不一致")
  }
  if expected_header.target() != observed_header.target() {
    raise error_invalid_format(
      "recording", "target 不一致（禁止跨 target 比对，VR-25）",
    )
  }
  // 结构校验：未知 t / id 倒序 / 缺 expect 必须在这里就失败（RF-10/11/12）
  let _ = parse_actions(
    tail(expected),
    validate_handles=check_handles,
    first_line=2,
  )
  // observed 侧不校验 handle 关系（A6：端口分配不同 handle 属行为差异）
  let _ = parse_actions(tail(observed), validate_handles=false, first_line=2)
  let expected_ids : Array[String] = []
  let expected_expects : Array[Json] = []
  let observed_ids : Array[String] = []
  let observed_expects : Array[Json] = []
  let mut index = 1
  while index < expected.length() {
    let value = action_json(expected[index])
    let id = match value {
      Object(map) =>
        match map.get("id") {
          Some(String(text)) => text
          _ => raise error_invalid_format("action", "缺少 id")
        }
      _ => raise error_invalid_format("action", "必须是对象")
    }
    let expect = action_expect_of(value)
    check_native_sentinels(expect, expected_header.target())
    expected_ids.push(id)
    expected_expects.push(expect)
    index = index + 1
  }
  index = 1
  while index < observed.length() {
    let value = action_json(observed[index])
    let id = match value {
      Object(map) =>
        match map.get("id") {
          Some(String(text)) => text
          _ => raise error_invalid_format("action", "缺少 id")
        }
      _ => raise error_invalid_format("action", "必须是对象")
    }
    let expect = action_expect_of(value)
    check_native_sentinels(expect, observed_header.target())
    observed_ids.push(id)
    observed_expects.push(expect)
    index = index + 1
  }
  let diffs : Array[CaseDiff] = []
  let mut i = 0
  let mut j = 0
  while i < expected_ids.length() || j < observed_ids.length() {
    if i >= expected_ids.length() {
      let empty : Array[FieldDiff] = []
      diffs.push(CaseDiff::new(observed_ids[j], Extra, empty))
      j = j + 1
      continue
    }
    if j >= observed_ids.length() {
      let empty : Array[FieldDiff] = []
      diffs.push(CaseDiff::new(expected_ids[i], Missing, empty))
      i = i + 1
      continue
    }
    let expected_id = expected_ids[i]
    let observed_id = observed_ids[j]
    if expected_id == observed_id {
      for
        item in compare_expect(
          expected_expects[i],
          observed_expects[j],
          is_strict,
          expected_header.has_nondeterminism("time") ||
          observed_header.has_nondeterminism("time"),
          normalize_unicode,
          !is_strict &&
          (
            expected_header.has_nondeterminism("elapsed") ||
            observed_header.has_nondeterminism("elapsed")
          ),
          !is_strict &&
          (
            expected_header.has_nondeterminism("memory") ||
            observed_header.has_nondeterminism("memory")
          ),
          path_roots,
          tol,
        ) {
        diffs.push(CaseDiff::new(expected_id, item.kind(), item.fields()))
      }
      i = i + 1
      j = j + 1
    } else {
      let order = compare_action_ids(expected_id, observed_id)
      let empty : Array[FieldDiff] = []
      if order < 0 {
        diffs.push(CaseDiff::new(expected_id, Missing, empty))
        i = i + 1
      } else {
        diffs.push(CaseDiff::new(observed_id, Extra, empty))
        j = j + 1
      }
    }
  }
  diffs
}
