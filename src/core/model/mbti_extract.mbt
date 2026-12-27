///|
/// W93 / CS-98 / BI-20：`.mbti` 接口入口判定（按扩展名）。
/// `bridge --entry <pkg.generated.mbti>` 走 MoonBit 接口提取器，其余走 TS/JS 文本提取。
pub fn is_mbti_path(path : String) -> Bool {
  path.has_suffix(".mbti")
}

///|
/// `.mbti` 类型文本 → bridge IR 的 `ts_type`（BI-20）；映射不了返回 "unknown"。
fn mbti_ts_type(raw : String) -> String {
  let t = raw.trim().to_owned()
  match t {
    "String" => "string"
    "Int"
    | "Int32"
    | "Int64"
    | "Double"
    | "Float"
    | "Byte"
    | "UInt"
    | "UInt32"
    | "UInt64" => "number"
    "Bool" => "boolean"
    _ => if t.has_prefix("Array[") { "array" } else { "unknown" }
  }
}

///|
fn mbti_chars_slice(chars : Array[Char], start : Int32, end : Int32) -> String {
  let out = StringBuilder()
  let mut i = start
  while i < end && i < chars.length() {
    out.write_char(chars[i])
    i += 1
  }
  out.to_string()
}

///|
/// 按顶层逗号切分参数文本（括号/方括号/花括号内不切）。
fn mbti_split_params(text : String) -> Array[String] {
  let out : Array[String] = []
  let chars = text.to_array()
  let n = chars.length()
  let mut depth = 0
  let mut start = 0
  let mut i = 0
  while i < n {
    let ch = chars[i]
    if ch == '(' || ch == '[' || ch == '{' {
      depth += 1
    } else if ch == ')' || ch == ']' || ch == '}' {
      depth -= 1
    } else if ch == ',' && depth == 0 {
      let piece = mbti_chars_slice(chars, start, i).trim().to_owned()
      if !piece.is_empty() {
        out.push(piece)
      }
      start = i + 1
    }
    i += 1
  }
  if start < n {
    let piece = mbti_chars_slice(chars, start, n).trim().to_owned()
    if !piece.is_empty() {
      out.push(piece)
    }
  }
  out
}

///|
priv struct MbtiParam {
  name : String
  type_text : String
  optional : Bool
}

///|
/// 单个 `.mbti` 参数：`name : T` / `name? : T` / `name~ : T`，或纯位置的 `T`（命名 `argN`）。
fn mbti_parse_param(raw : String, index : Int32) -> MbtiParam {
  let trimmed = raw.trim().to_owned()
  match trimmed.find(" : ") {
    Some(pos) => {
      let head = trimmed[:pos].trim().to_owned()
      let tail = trimmed[pos + 3:].trim().to_owned()
      let optional = head.has_suffix("?") || head.has_suffix("~")
      let base = if optional {
        head[:head.length() - 1].trim().to_owned()
      } else {
        head
      }
      { name: ir_sanitize(base), type_text: tail, optional, }
    }
    None => {
      let optional = trimmed.has_suffix("?")
      let base = if optional {
        trimmed[:trimmed.length() - 1].trim().to_owned()
      } else {
        trimmed
      }
      { name: "arg" + (index + 1).to_string(), type_text: base, optional, }
    }
  }
}

///|
/// 接收者参数判定：首参为 `Self`、类型名本身，或 `self : …`。
fn mbti_is_receiver(raw : String, owner : String) -> Bool {
  let trimmed = raw.trim().to_owned()
  if trimmed == "Self" || trimmed == owner {
    true
  } else {
    match trimmed.find(" : ") {
      Some(pos) => {
        let head = trimmed[:pos].trim().to_owned()
        head == "self"
      }
      None => trimmed == "self"
    }
  }
}

///|
/// `mbti_parse_sig` 的解析结果。
priv struct MbtiSig {
  name : String
  params_text : String
  returns_text : String
  type_params : Array[String]
  raises : Bool
}

///|
/// 解析一行 `pub fn <name>[(...)]? (<params>) [-> <ret>] [raise ...]`。
/// 不是 `pub fn` 行或括号不闭合 → None。
fn mbti_parse_sig(line : String) -> MbtiSig? {
  if !line.has_prefix("pub fn ") {
    return None
  }
  let rest = line["pub fn ".length():].to_owned()
  let chars = rest.to_array()
  let n = chars.length()
  let mut i = 0
  let mut paren = -1
  let mut bracket = -1
  while i < n && paren < 0 && bracket < 0 {
    let ch = chars[i]
    if ch == '(' {
      paren = i
    } else if ch == '[' {
      bracket = i
    }
    i += 1
  }
  let name_end = if paren >= 0 { paren } else { bracket }
  if name_end <= 0 {
    return None
  }
  let name = mbti_chars_slice(chars, 0, name_end).trim().to_owned()
  let type_params : Array[String] = []
  let mut open = paren
  if bracket >= 0 && (paren < 0 || bracket < paren) {
    let mut depth = 0
    let mut j = bracket
    let mut close = -1
    while j < n && close < 0 {
      if chars[j] == '[' {
        depth += 1
      } else if chars[j] == ']' {
        depth -= 1
        if depth == 0 {
          close = j
        }
      }
      j += 1
    }
    if close < 0 {
      return None
    }
    let tp_text = mbti_chars_slice(chars, bracket + 1, close)
    for piece in tp_text.split(",") {
      let t = piece.trim().to_owned()
      if !t.is_empty() {
        type_params.push(t)
      }
    }
    let mut k = close + 1
    let mut next_paren = -1
    while k < n && next_paren < 0 {
      if chars[k] == '(' {
        next_paren = k
      }
      k += 1
    }
    open = next_paren
  }
  if open < 0 {
    return None
  }
  let mut depth = 0
  let mut j = open
  let mut close = -1
  while j < n && close < 0 {
    if chars[j] == '(' {
      depth += 1
    } else if chars[j] == ')' {
      depth -= 1
      if depth == 0 {
        close = j
      }
    }
    j += 1
  }
  if close < 0 {
    return None
  }
  let params_text = mbti_chars_slice(chars, open + 1, close)
  let tail = mbti_chars_slice(chars, close + 1, n).trim().to_owned()
  let raises = tail.contains(" raise")
  let returns_text = if tail.has_prefix("->") {
    let raw_ret = tail["->".length():].trim().to_owned()
    match raw_ret.find(" raise") {
      Some(pos) => raw_ret[:pos].trim().to_owned()
      None => raw_ret
    }
  } else {
    ""
  }
  Some({ name, params_text, returns_text, type_params, raises, })
}

///|
/// 声明类型行：`pub struct X…` / `pub(all) struct X…` / `pub enum X…` / `pub(all) enum X…`。
fn mbti_declared_type(line : String) -> String? {
  let trimmed = line.trim().to_owned()
  for
    prefix in ["pub(all) struct ", "pub struct ", "pub(all) enum ", "pub enum "] {
    if trimmed.has_prefix(prefix) {
      let rest = trimmed[prefix.length():].to_owned()
      let out = StringBuilder()
      for ch in rest.to_array() {
        if ch.is_ascii_alphabetic() || ch.is_ascii_digit() || ch == '_' {
          out.write_char(ch)
        } else {
          break
        }
      }
      let name = out.to_string()
      if !name.is_empty() {
        return Some(name)
      }
    }
  }
  None
}

///|
fn mbti_params_json(
  sig : MbtiSig,
  skip_receiver : Bool,
  owner_label : String,
  unit : String,
  untyped : Array[Json],
) -> Array[Json] {
  let params : Array[Json] = []
  let mut index = 0
  for raw in mbti_split_params(sig.params_text) {
    if skip_receiver && index == 0 && mbti_is_receiver(raw, owner_label) {
      index += 1
      continue
    }
    let p = mbti_parse_param(raw, index)
    let ts_type = mbti_ts_type(p.type_text)
    if ts_type == "unknown" {
      untyped.push(
        ir_untyped_json(unit + ":" + owner_label + "/" + p.name, "type-unknown"),
      )
    }
    params.push(ir_param_json(p.name, ts_type, p.optional, false))
    index += 1
  }
  params
}

///|
fn mbti_export_json(
  name : String,
  file : String,
  line : Int32,
  params : Array[Json],
  returns : String,
  raises : Bool,
  type_params : Array[String],
) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["name"] = Json::string(name)
  obj["kind"] = Json::string("function")
  obj["file"] = Json::string(file)
  obj["line"] = Json::number(line.to_double())
  obj["params"] = Json::array(params)
  obj["returns"] = Json::string(returns)
  obj["is_async"] = Json::boolean(false)
  obj["is_generator"] = Json::boolean(false)
  obj["type_params"] = Json::array(type_params.map(Json::string))
  obj["raises"] = Json::array(if raises { [Json::string("Error")] } else { [] })
  Json::object(obj)
}

///|
fn mbti_method_json(
  name : String,
  params : Array[Json],
  returns : String,
) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["name"] = Json::string(name)
  obj["params"] = Json::array(params)
  obj["returns"] = Json::string(returns)
  obj["is_async"] = Json::boolean(false)
  Json::object(obj)
}

///|
/// 从 `.mbti`（`moon info` 产出的包接口）提取 bridge IR（W93 / CS-98 / BI-20）。
/// 只做文本级接口扫描：顶层 `pub fn` → `exports[]`；同文件声明类型的 `Type::method` → `classes[]`
/// （`Type::new(...) -> Self` 归 constructor）；未映射类型登记 `untyped`（不静默落 Json）。
pub fn extract_ir_from_mbti(
  unit~ : String,
  entry~ : String,
  source~ : String,
  moon_version~ : String,
) -> String {
  let lines : Array[String] = []
  for line in source.split("\n") {
    lines.push(line.to_owned())
  }
  // 第一遍：收集声明的类型名与行号
  let declared : Map[String, Int32] = Map([])
  let mut li = 0
  for raw in lines {
    match mbti_declared_type(raw) {
      Some(name) =>
        if !declared.contains(name) {
          declared[name] = (li + 1).to_int()
        }
      None => ()
    }
    li += 1
  }
  let exports : Array[Json] = []
  let classes_list : Array[Json] = []
  let untyped : Array[Json] = []
  let methods_map : Map[String, Array[Json]] = Map([])
  let ctor_map : Map[String, Array[Json]] = Map([])
  let class_order : Array[String] = []
  let mut line_no = 0
  for raw in lines {
    line_no += 1
    let line = raw.trim().to_owned()
    let sig = match mbti_parse_sig(line) {
      Some(s) => s
      None => continue
    }
    let (owner_opt, fn_name) = match sig.name.find("::") {
      Some(pos) =>
        (
          Some(sig.name[:pos].trim().to_owned()),
          sig.name[pos + 2:].trim().to_owned(),
        )
      None => (None, sig.name)
    }
    match owner_opt {
      None => {
        let owner_label = fn_name
        let params = mbti_params_json(sig, false, owner_label, unit, untyped)
        let returns = mbti_ts_type(sig.returns_text)
        if sig.returns_text != "" && returns == "unknown" {
          untyped.push(
            ir_untyped_json(
              unit + ":" + fn_name + "/return",
              "return-type-unknown",
            ),
          )
        }
        if sig.type_params.length() > 0 {
          untyped.push(
            ir_untyped_json(unit + ":" + fn_name, "type-params-unflattened"),
          )
        }
        exports.push(
          mbti_export_json(
            fn_name,
            entry,
            line_no,
            params,
            returns,
            sig.raises,
            sig.type_params,
          ),
        )
      }
      Some(owner) => {
        if !declared.contains(owner) {
          untyped.push(
            ir_untyped_json(unit + ":" + sig.name, "method-owner-unknown"),
          )
          continue
        }
        let params = mbti_params_json(sig, true, owner, unit, untyped)
        let returns = mbti_ts_type(sig.returns_text)
        let is_self_ctor = fn_name == "new" && sig.returns_text.trim() == "Self"
        if is_self_ctor {
          if !class_order.contains(owner) {
            class_order.push(owner)
          }
          ctor_map[owner] = params
          continue
        }
        if sig.returns_text != "" && returns == "unknown" {
          untyped.push(
            ir_untyped_json(
              unit + ":" + owner + "/" + fn_name + "/return",
              "return-type-unknown",
            ),
          )
        }
        if !class_order.contains(owner) {
          class_order.push(owner)
        }
        let method_json = mbti_method_json(fn_name, params, returns)
        match methods_map.get(owner) {
          Some(arr) => arr.push(method_json)
          None => methods_map[owner] = [method_json]
        }
      }
    }
  }
  for owner in class_order {
    let class_obj : Map[String, Json] = Map([])
    class_obj["name"] = Json::string(owner)
    class_obj["file"] = Json::string(entry)
    class_obj["line"] = Json::number(
      match declared.get(owner) {
        Some(n) => n.to_double()
        None => 0.0
      },
    )
    class_obj["constructor"] = Json::array(
      match ctor_map.get(owner) {
        Some(arr) => arr
        None => []
      },
    )
    class_obj["methods"] = Json::array(
      match methods_map.get(owner) {
        Some(arr) => arr
        None => []
      },
    )
    classes_list.push(Json::object(class_obj))
  }
  let ir : Map[String, Json] = Map([])
  ir["schema"] = Json::string("moonbit-anything/bridge-ir@1")
  ir["unit"] = Json::string(unit)
  let src : Map[String, Json] = Map([])
  src["lang"] = Json::string("mbti")
  src["entry"] = Json::string(entry)
  src["files"] = Json::array([Json::string(entry)])
  ir["source"] = Json::object(src)
  let parser : Map[String, Json] = Map([])
  parser["name"] = Json::string("moonbit-mbti-extractor")
  parser["version"] = Json::string("0.1.0")
  ir["parser"] = Json::object(parser)
  let toolchain : Map[String, Json] = Map([])
  toolchain["moon"] = Json::string(moon_version)
  ir["toolchain"] = Json::object(toolchain)
  ir["exports"] = Json::array(exports)
  ir["classes"] = Json::array(classes_list)
  ir["errors"] = Json::array([])
  ir["untyped"] = Json::array(untyped)
  Json::object(ir).stringify(indent=2)
}
