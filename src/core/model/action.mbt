///|
/// 录制中的一条动作（docs/03-spec/recording-format.md §3，RF-10…RF-12）
/// 字段顺序：id, kind
pub struct Action(String, String)

///|
pub fn Action::id(self : Action) -> String {
  self.0
}

///|
pub fn Action::kind(self : Action) -> String {
  self.1
}

///|
fn is_digit_char(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
/// RF-10：id 形如 `c` + ≥4 位十进制
pub fn is_valid_action_id(id : String) -> Bool {
  let len = id.length()
  if len < 5 {
    return false
  }
  if id.get_char(0) != Some('c') {
    return false
  }
  let mut i = 1
  while i < len {
    match id.get_char(i) {
      Some(ch) => if !is_digit_char(ch) { return false }
      None => return false
    }
    i = i + 1
  }
  true
}

///|
fn action_kind(value : Json) -> String raise EngineError {
  match value {
    Object(map) =>
      match map.get("t") {
        Some(kind) =>
          match kind {
            String(text) =>
              match ActionKind::parse(text) {
                Some(kind) => kind.to_string()
                None =>
                  raise error_invalid_format("action", "未知的 t: \{text}")
              }
            _ => raise error_invalid_format("action", "t 必须是字符串")
          }
        None => raise error_invalid_format("action", "缺少 t")
      }
    _ =>
      raise error_invalid_format("action", "每条动作必须是 JSON 对象")
  }
}

///|
fn action_id(value : Json) -> String raise EngineError {
  match value {
    Object(map) =>
      match map.get("id") {
        Some(id) =>
          match id {
            String(text) =>
              if is_valid_action_id(text) {
                text
              } else {
                raise error_invalid_format("action", "非法 id: \{text}")
              }
            _ => raise error_invalid_format("action", "id 必须是字符串")
          }
        None => raise error_invalid_format("action", "缺少 id")
      }
    _ =>
      raise error_invalid_format("action", "每条动作必须是 JSON 对象")
  }
}

///|
fn action_has_expect(value : Json) -> Bool {
  match value {
    Object(map) =>
      match map.get("expect") {
        Some(inner) =>
          match inner {
            Object(_) => true
            _ => false
          }
        None => false
      }
    _ => false
  }
}

///|
/// 解析单行动作（行内规则）；`handles` 在 ctor 成功时原地追加（供后续 method 引用）。
fn parse_action_line(
  line : String,
  check_handles : Bool,
  handles : Array[String],
) -> Action raise EngineError {
  if line.trim().is_empty() {
    raise error_invalid_format("action", "空行非法")
  }
  // RF-33：逐行容忍 UTF-8 BOM
  let json = @json.parse(strip_bom(line).clamped_view()) catch {
    _ => raise error_invalid_format("action", "不是合法 JSON")
  }
  let id = action_id(json)
  let kind = action_kind(json)
  if !action_has_expect(json) {
    raise error_invalid_format(id, "缺少 expect")
  }
  let obj = match json {
    Object(map) => map
    _ => raise error_invalid_format("action", "必须是对象")
  }
  // W50 / RF-13：call 动作的 expect.exit 必填且必须是整数（信号退出记为负数）
  if ActionKind::parse(kind) is Some(Call) {
    let expect = match obj.get("expect") {
      Some(Object(map)) => map
      _ => raise error_invalid_format(id, "缺少 expect")
    }
    match expect.get("exit") {
      Some(Number(d, ..)) => {
        let iv = d.to_int()
        if iv.to_double() != d {
          raise error_invalid_format(
            id, "expect.exit 必须是整数（RF-13）",
          )
        }
      }
      Some(_) =>
        raise error_invalid_format(id, "expect.exit 必须是整数（RF-13）")
      None => raise error_invalid_format(id, "缺少 expect.exit（RF-13）")
    }
  }
  if check_handles {
    match ActionKind::parse(kind) {
      Some(Ctor) => {
        let input = match obj.get("input") {
          Some(Object(map)) => map
          _ => raise error_invalid_format(id, "ctor 缺少 input")
        }
        match input.get("class") {
          Some(String(text)) =>
            if text.trim().is_empty() {
              raise error_invalid_format(
                id, "ctor 的 input.class 不能为空",
              )
            }
          _ => raise error_invalid_format(id, "ctor 缺少 input.class")
        }
        let expect = match obj.get("expect") {
          Some(Object(map)) => map
          _ => raise error_invalid_format(id, "ctor 缺少 expect")
        }
        match expect.get("handle") {
          Some(String(handle)) =>
            if handles.contains(handle) {
              raise error_invalid_format(id, "handle 重复: \{handle}")
            } else {
              handles.push(handle)
            }
          _ =>
            raise error_invalid_format(
              id, "ctor 必须在 expect.handle 中建立 handle",
            )
        }
      }
      Some(Method) => {
        let input = match obj.get("input") {
          Some(Object(map)) => map
          _ => raise error_invalid_format(id, "method 缺少 input")
        }
        match input.get("handle") {
          Some(String(handle)) =>
            if !handles.contains(handle) {
              raise error_invalid_format(
                id,
                "method 引用了未建立的 handle: \{handle}",
              )
            }
          _ => raise error_invalid_format(id, "method 缺少 input.handle")
        }
        match input.get("method") {
          Some(String(text)) =>
            if text.trim().is_empty() {
              raise error_invalid_format(
                id, "method 的 input.method 不能为空",
              )
            }
          _ => raise error_invalid_format(id, "method 缺少 input.method")
        }
      }
      _ => ()
    }
  }
  Action(id, kind)
}

///|
/// 解析动作行（不含 header）。规则：
/// RF-03 保序、RF-10 id 唯一且递增、RF-11 未知 t 报错、RF-12 expect 必填、RF-05 空行非法、
/// RF-27 ctor/method 必填字段、RF-28 handle 建立与引用。
/// `validate_handles=false` 用于 observed 侧（端口可能分配不同 handle，属行为差异而非格式错误）。
/// W144 / CS-149：`first_line` 指定 `lines[0]` 对应的文件行号（默认 1；去掉 header 后传 2），
/// 错误消息带「第 N 行: 」前缀（ER-08 `context.line` 来源）。
/// W149 / CS-154：`line_numbers` 可为每行指定物理行号（含被跳过的空行时仍准确）。
pub fn parse_actions(
  lines : Array[String],
  validate_handles? : Bool,
  first_line? : Int32,
  line_numbers? : Array[Int32],
) -> Array[Action] raise EngineError {
  let check_handles = match validate_handles {
    Some(flag) => flag
    None => true
  }
  let start = match first_line {
    Some(n) => n
    None => 1
  }
  let actions : Array[Action] = []
  let handles : Array[String] = []
  let mut last_id = ""
  let mut index = 0
  for line in lines {
    let line_no = match line_numbers {
      Some(numbers) =>
        if index < numbers.length() {
          numbers[index]
        } else {
          start + index
        }
      None => start + index
    }
    index = index + 1
    let action = parse_action_line(line, check_handles, handles) catch {
      err => raise error_with_line(err, line_no)
    }
    if last_id != "" && compare_action_ids(action.id(), last_id) <= 0 {
      raise error_with_line(
        error_invalid_format(action.id(), "id 必须递增且唯一"),
        line_no,
      )
    }
    last_id = action.id()
    actions.push(action)
  }
  actions
}
