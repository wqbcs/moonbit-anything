///|
/// 一个生成文件：字段顺序 path, content
pub struct GeneratedFile(String, String)

///|
pub fn GeneratedFile::path(self : GeneratedFile) -> String {
  self.0
}

///|
pub fn GeneratedFile::content(self : GeneratedFile) -> String {
  self.1
}

///|
fn gen_file(path : String, content : String) -> GeneratedFile {
  GeneratedFile(path, content)
}

///|
/// 端口包自带的错误定义（BG-19）：`src/port.mbt` 的桩用 `raise EngineError` +
/// `error_io(...)` 占位，若生成物里不定义这两者，骨架必然编译失败（BG-16）。
/// 只保留 `Io` 一个分支：未实现桩的错误语义单一，实现方可按需扩展。
fn port_error_text() -> String {
  let lines : Array[String] = []
  lines.push("///|")
  lines.push("/// 由 moonbit-anything bridge 生成的错误类型。")
  lines.push(
    "/// 桩函数在实现前用 `raise error_io(...)` 占位；实现时按业务需要扩展或替换。",
  )
  lines.push("")
  lines.push("///|")
  lines.push("pub suberror EngineError {")
  lines.push("  Io(String)")
  lines.push("}")
  lines.push("")
  lines.push("///|")
  lines.push("pub fn error_io(message : String) -> EngineError {")
  lines.push("  Io(message)")
  lines.push("}")
  lines.join(nl()) + nl()
}

///|
/// 由录制生成端口骨架（docs/03-spec/bridge-output.md BG-01…BG-09）。
/// 纯函数：只根据 action 的 id 生成桩，**不读取也不写回任何录制值**（BG-04）。
pub fn generate_port(
  expected : Array[String],
  unit~ : String,
  target~ : String = "js",
) -> Array[GeneratedFile] raise EngineError {
  if expected.length() == 0 {
    raise error_invalid_format("recording", "录制不能为空")
  }
  let header = parse_header(expected[0])
  let actions = parse_actions(tail(expected), first_line=2)
  for action in actions {
    match ActionKind::parse(action.kind()) {
      Some(Call) => ()
      _ =>
        raise error_invalid_format(
          "bridge",
          "bridge 录制模式仅支持 call 录制（遇到 t=\{action.kind()}）；HTTP/stateful 录制请用 --entry/--ir 或手写端口入口",
        )
    }
  }
  let mod_text = "name = \"" +
    unit +
    "_port\"" +
    nl() +
    "version = \"0.1.0\"" +
    nl() +
    "license = \"Apache-2.0\"" +
    nl() +
    "preferred_target = \"" +
    target +
    "\"" +
    nl()
  // BG-20：骨架里无人使用 `@json`，import 会触发 unused_package 警告；
  // 桩函数签名用的是预置 `Json`，故 pkg 只留提示注释。
  let pkg_text = "// 无外部依赖：桩函数只用预置 `Json` 类型。" +
    nl() +
    "// 实现时如需 `@json` 能力，在此加：import { \"moonbitlang/core/json\" }" +
    nl()
  let port_lines : Array[String] = []
  port_lines.push("///|")
  port_lines.push(
    "/// 由 moonbit-anything bridge 生成的端口骨架（unit=" +
    unit +
    "）",
  )
  port_lines.push(
    "/// 每个 `cNNNN` 对应录制里的一条例 action；未实现前请保持 raise。",
  )
  for action in actions {
    port_lines.push("")
    port_lines.push("///|")
    port_lines.push(
      "pub fn " + action.id() + "(input : Json) -> Json raise EngineError {",
    )
    port_lines.push("  let _ = input")
    port_lines.push("  raise error_io(\"TODO: 实现 " + action.id() + "\")")
    port_lines.push("}")
  }
  let readme = "# " +
    unit +
    "_port" +
    nl() +
    nl() +
    "由 `moonbit-anything bridge` 生成。步骤：" +
    nl() +
    nl() +
    "1. 实现 `src/port.mbt` 里的桩函数（每个 `cNNNN` 对应一条录制 action）。" +
    nl() +
    "2. 补齐一个可执行入口（例如 `cmd/main.mbt`），按录制顺序调用桩函数并输出 `expect` 结构。" +
    nl() +
    "3. 用内建回放器产出 observed：`moonbit-anything replay <recording.jsonl> --entry <你的入口> --out observed.jsonl`，再跑 `moonbit-anything diff <unit>`。" +
    nl()
  let files : Array[GeneratedFile] = []
  files.push(gen_file("moon.mod", mod_text))
  files.push(gen_file("src/moon.pkg", pkg_text))
  files.push(gen_file("src/port.mbt", port_lines.join(nl()) + nl()))
  files.push(gen_file("src/error.mbt", port_error_text()))
  files.push(gen_file("README.md", readme))
  // header 仅用于校验（unit 一致性），不进入产物
  let _ = header
  files
}

///|
/// 把任意名字清洗为合法 MoonBit 标识符：只保留字母数字下划线，首字符必须是字母
fn sanitize_ident(name : String) -> String {
  let out : StringBuilder = StringBuilder()
  for ch in name.to_array() {
    if ch.is_ascii_alphabetic() || ch.is_ascii_digit() || ch == '_' {
      out.write_iter(String::from_array([ch]).to_array().iter())
    } else {
      out.write_iter(String::from_array(['_']).to_array().iter())
    }
  }
  let text = out.to_string()
  if text.length() == 0 {
    return "unnamed"
  }
  match text.get_char(0) {
    Some(ch) => if ch.is_ascii_digit() { "x" + text } else { text }
    None => "unnamed"
  }
}

///|
/// 类型名：首字母大写（`3DThing` → `X3DThing`）
fn sanitize_type_name(name : String) -> String {
  let base = sanitize_ident(name)
  match base.get_char(0) {
    Some(ch) =>
      if ch.is_ascii_uppercase() {
        base
      } else {
        String::from_array([ch.to_ascii_uppercase()]) + base[1:].to_owned()
      }
    None => "Unnamed"
  }
}

///|
/// 函数名：snake_case，且不与已用名冲突（冲突时追加 `_2`、`_3`）
fn unique_fn_name(raw : String, used : Array[String]) -> String {
  let base = camel_to_snake(sanitize_ident(raw))
  let mut candidate = base
  let mut suffix = 2
  while used.contains(candidate) {
    candidate = base + "_" + suffix.to_string()
    suffix = suffix + 1
  }
  used.push(candidate)
  candidate
}

///|
fn mbt_type(ts_type : String) -> String {
  match ts_type {
    "string" => "String"
    "number" => "Double"
    "boolean" => "Bool"
    "array" => "Array[Json]"
    _ => "Json"
  }
}

///|
fn camel_to_snake(name : String) -> String {
  let out : StringBuilder = StringBuilder()
  for ch in name.to_array() {
    if ch.is_ascii_uppercase() {
      out.write_iter(
        String::from_array(['_', ch.to_ascii_lowercase()]).to_array().iter(),
      )
    } else {
      out.write_iter(String::from_array([ch]).to_array().iter())
    }
  }
  out.to_string()
}

///|
/// PascalCase → snake_case 的作用域变体（`URLParser` → `url_parser`，`Counter` → `counter`）
fn lower_first(name : String) -> String {
  let chars = name.to_array()
  let n = chars.length()
  let out : StringBuilder = StringBuilder()
  for i in 0..<n {
    let ch = chars[i]
    if ch.is_ascii_uppercase() {
      let prev_lower = i > 0 && chars[i - 1].is_ascii_lowercase()
      let next_lower = i + 1 < n && chars[i + 1].is_ascii_lowercase()
      // 词边界：小写后接大写，或连续大写后接小写（URL|Parser）
      if i > 0 && (prev_lower || next_lower) {
        out.write_iter(String::from_array(['_']).to_array().iter())
      }
      out.write_iter(
        String::from_array([ch.to_ascii_lowercase()]).to_array().iter(),
      )
    } else {
      out.write_iter(String::from_array([ch]).to_array().iter())
    }
  }
  out.to_string()
}

///|
fn ir_classes(ir : Json) -> Array[Json] {
  match ir {
    Object(map) =>
      match map.get("classes") {
        Some(Array(items)) => items
        _ => []
      }
    _ => []
  }
}

///|
fn ir_exports(ir : Json) -> Array[Json] {
  match ir {
    Object(map) =>
      match map.get("exports") {
        Some(Array(items)) => items
        _ => []
      }
    _ => []
  }
}

///|
/// 由 bridge IR 生成端口骨架（BI-01…BI-19 的消费端）。
/// 与 `generate_port` 的区别：函数名与参数来自**真实导出面**，而不是 action id。
pub fn generate_port_from_ir(
  ir_text : String,
  unit~ : String,
  target~ : String = "js",
) -> Array[GeneratedFile] raise EngineError {
  let ir = @json.parse(ir_text.clamped_view()) catch {
    _ => raise error_invalid_format("bridge-ir", "不是合法 JSON")
  }
  let schema = match ir {
    Object(map) =>
      match map.get("schema") {
        Some(String(text)) => text
        _ => ""
      }
    _ => ""
  }
  if schema != "moonbit-anything/bridge-ir@1" {
    raise error_invalid_format("bridge-ir", "不支持的 schema: \{schema}")
  }
  let lines : Array[String] = []
  lines.push("///|")
  lines.push(
    "/// 由 moonbit-anything bridge --ir 生成（unit=" + unit + "）",
  )
  lines.push(
    "/// 函数名与参数来自源程序的真实导出面；未实现前请保持 raise。",
  )
  let used : Array[String] = []
  for item in ir_exports(ir) {
    match item {
      Object(map) => {
        let name = match map.get("name") {
          Some(String(text)) => text
          _ => ""
        }
        if name != "" {
          let params : Array[String] = []
          match map.get("params") {
            Some(Array(values)) =>
              for param in values {
                match param {
                  Object(p) => {
                    let pname = match p.get("name") {
                      Some(String(text)) => text
                      _ => "arg"
                    }
                    let ptype = match p.get("ts_type") {
                      Some(String(text)) => mbt_type(text)
                      _ => "Json"
                    }
                    params.push(pname + " : " + ptype)
                  }
                  _ => ()
                }
              }
            _ => ()
          }
          lines.push("")
          lines.push("///|")
          lines.push(
            "pub fn " +
            unique_fn_name(name, used) +
            "(" +
            params.join(", ") +
            ") -> Json raise EngineError {",
          )
          for param in params {
            let pname = match param.find(" ") {
              Some(pos) => param[:pos].to_owned()
              None => param
            }
            lines.push("  let _ = " + pname)
          }
          lines.push("  raise error_io(\"TODO: 实现 " + name + "\")")
          lines.push("}")
        }
      }
      _ => ()
    }
  }
  // class → struct + 方法桩（BG-15）
  for item in ir_classes(ir) {
    match item {
      Object(map) => {
        let cname = match map.get("name") {
          Some(String(text)) => text
          _ => ""
        }
        if cname != "" {
          lines.push("")
          lines.push("///|")
          lines.push(
            "/// 源程序里的 class `" +
            cname +
            "`：状态用 `Json` 承载，具体字段请按需替换",
          )
          let type_name = sanitize_type_name(cname)
          lines.push("pub struct " + type_name + "(Json)")
          let ctor_params : Array[String] = []
          match map.get("constructor") {
            Some(Array(ctors)) =>
              for param in ctors {
                match param {
                  Object(p) => {
                    let pname = match p.get("name") {
                      Some(String(text)) => text
                      _ => "arg"
                    }
                    let ptype = match p.get("ts_type") {
                      Some(String(text)) => mbt_type(text)
                      _ => "Json"
                    }
                    ctor_params.push(pname + " : " + ptype)
                  }
                  _ => ()
                }
              }
            _ => ()
          }
          lines.push("")
          lines.push("///|")
          lines.push(
            "pub fn " +
            unique_fn_name(lower_first(type_name) + "_new", used) +
            "(" +
            ctor_params.join(", ") +
            ") -> " +
            type_name +
            " raise EngineError {",
          )
          for param in ctor_params {
            let pname = match param.find(" ") {
              Some(pos) => param[:pos].to_owned()
              None => param
            }
            lines.push("  let _ = " + pname)
          }
          lines.push("  raise error_io(\"TODO: 实现 " + cname + " 构造\")")
          lines.push("}")
          let used_methods : Array[String] = []
          match map.get("methods") {
            Some(Array(methods)) =>
              for method_item in methods {
                match method_item {
                  Object(m) => {
                    let mname = match m.get("name") {
                      Some(String(text)) => text
                      _ => ""
                    }
                    if mname != "" {
                      let params : Array[String] = []
                      match m.get("params") {
                        Some(Array(values)) =>
                          for param in values {
                            match param {
                              Object(p) => {
                                let pname = match p.get("name") {
                                  Some(String(text)) => text
                                  _ => "arg"
                                }
                                let ptype = match p.get("ts_type") {
                                  Some(String(text)) => mbt_type(text)
                                  _ => "Json"
                                }
                                params.push(pname + " : " + ptype)
                              }
                              _ => ()
                            }
                          }
                        _ => ()
                      }
                      lines.push("")
                      lines.push("///|")
                      let suffix = if params.length() == 0 {
                        ""
                      } else {
                        ", " + params.join(", ")
                      }
                      lines.push(
                        "pub fn " +
                        type_name +
                        "::" +
                        unique_fn_name(mname, used_methods) +
                        "(self : " +
                        type_name +
                        suffix +
                        ") -> Json raise EngineError {",
                      )
                      lines.push("  let _ = self")
                      for param in params {
                        let pname = match param.find(" ") {
                          Some(pos) => param[:pos].to_owned()
                          None => param
                        }
                        lines.push("  let _ = " + pname)
                      }
                      lines.push(
                        "  raise error_io(\"TODO: 实现 " +
                        cname +
                        "." +
                        mname +
                        "\")",
                      )
                      lines.push("}")
                    }
                  }
                  _ => ()
                }
              }
            _ => ()
          }
        }
      }
      _ => ()
    }
  }
  let mod_text = "name = \"" +
    unit +
    "_port\"" +
    nl() +
    "version = \"0.1.0\"" +
    nl() +
    "license = \"Apache-2.0\"" +
    nl() +
    "preferred_target = \"" +
    target +
    "\"" +
    nl()
  // BG-20：骨架里无人使用 `@json`，import 会触发 unused_package 警告；
  // 桩函数签名用的是预置 `Json`，故 pkg 只留提示注释。
  let pkg_text = "// 无外部依赖：桩函数只用预置 `Json` 类型。" +
    nl() +
    "// 实现时如需 `@json` 能力，在此加：import { \"moonbitlang/core/json\" }" +
    nl()
  let readme = "# " +
    unit +
    "_port" +
    nl() +
    nl() +
    "由 `bridge --ir` 生成：桩函数对应源程序的导出面。实现后由内建回放器（`moonbit-anything replay --entry <你的入口>`）调用。" +
    nl()
  let files : Array[GeneratedFile] = []
  files.push(gen_file("moon.mod", mod_text))
  files.push(gen_file("src/moon.pkg", pkg_text))
  files.push(gen_file("src/port.mbt", lines.join(nl()) + nl()))
  files.push(gen_file("src/error.mbt", port_error_text()))
  files.push(gen_file("README.md", readme))
  files
}

///|
fn ir_untyped(ir : Json) -> Array[Json] {
  match ir {
    Object(map) =>
      match map.get("untyped") {
        Some(Array(items)) => items
        _ => []
      }
    _ => []
  }
}

///|
/// IR 的 `untyped[]` 渲染成 Markdown（BG-13：类型推断的缺口必须可见）。
/// 没有 untyped 项时返回空串。
pub fn untyped_report(ir_text : String) -> String raise EngineError {
  let ir = @json.parse(ir_text.clamped_view()) catch {
    _ => raise error_invalid_format("bridge-ir", "不是合法 JSON")
  }
  let items = ir_untyped(ir)
  if items.length() == 0 {
    return ""
  }
  let lines : Array[String] = []
  lines.push("# 未推断出的类型")
  lines.push("")
  lines.push(
    "以下位置的类型由 `bridge` 兜底为 `Json`，**请人工确认**后再依赖签名：",
  )
  lines.push("")
  lines.push("| 位置 | 原因 |")
  lines.push("| --- | --- |")
  for item in items {
    match item {
      Object(map) => {
        let location = match map.get("where") {
          Some(String(text)) => text
          _ => ""
        }
        let reason = match map.get("reason") {
          Some(String(text)) => text
          _ => ""
        }
        if location != "" {
          lines.push("| " + location + " | " + reason + " |")
        }
      }
      _ => ()
    }
  }
  lines.join(nl()) + nl()
}

///|
/// CS-30：`bridge --lang` 仅支持 `js`（v0.1）；缺省 `js`，其它值 → `Usage`（2）。
pub fn resolve_bridge_lang(raw : String?) -> String raise EngineError {
  match raw {
    None => "js"
    Some(text) =>
      if text == "js" {
        "js"
      } else {
        raise error_usage(
          "bridge --lang 仅支持 js（v0.1），实际: " + text,
        )
      }
  }
}

///|
/// CS-30：`bridge --target` 缺省 `js`；仅 `js`/`native`（wasm-gc 为 v0.2 实验），
/// 写入生成物 `moon.mod` 的 `preferred_target`。其它值 → `Usage`（2）。
pub fn resolve_bridge_target(raw : String?) -> String raise EngineError {
  match raw {
    None => "js"
    Some(text) =>
      if text == "js" || text == "native" {
        text
      } else {
        raise error_usage(
          "bridge --target 仅支持 js/native（wasm-gc 为 v0.2 实验），实际: " +
          text,
        )
      }
  }
}

///|
/// W131 / CS-136：`bridge --json` 报告（`moonbit-anything/bridge@1`）：
/// `{schema, unit, target, source, out, files, untyped, manifest_updated}`——
/// `files` 为相对 `out` 的生成文件路径（含可选 `UNTYPED.md`）；`source` 为 `ir`/`recording`。
pub fn bridge_report_json(
  unit~ : String,
  target~ : String,
  source~ : String,
  out~ : String,
  files~ : Array[String],
  untyped~ : Bool,
  manifest_updated~ : Bool,
) -> Json {
  let file_items : Array[Json] = []
  for name in files {
    file_items.push(Json::string(name))
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/bridge@1")
  top["unit"] = Json::string(unit)
  top["target"] = Json::string(target)
  top["source"] = Json::string(source)
  top["out"] = Json::string(out)
  top["files"] = Json::array(file_items)
  top["untyped"] = Json::boolean(untyped)
  top["manifest_updated"] = Json::boolean(manifest_updated)
  Json::object(top)
}
