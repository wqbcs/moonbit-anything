///|
/// bridge IR 的 MoonBit 侧文本级导出面提取（ADR-0010 / BI-01…BI-06 / IP-07）。
/// 只做**文本级**扫描（不做类型推断）：ESM named export function / `export const` 箭头函数 /
/// `export class` 的 constructor 与方法。复杂语法（重载、默认导出对象、动态导出）会落到 `untyped` 或直接忽略，
/// 与旧 `bridge/extract-ir.mjs` 的行为保持同级并诚实声明。
fn ir_sanitize(name : String) -> String {
  let out = StringBuilder()
  for ch in name.to_array() {
    if ch.is_ascii_alphabetic() || ch.is_ascii_digit() || ch == '_' {
      out.write_char(ch)
    } else {
      out.write_char('_')
    }
  }
  out.to_string()
}

///|
/// 从参数文本推断类型（极简规则；推断不出返回 "unknown" 并登记 untyped）。
fn ir_infer_type(param : String) -> String {
  match param.find(":") {
    Some(index) => {
      let raw = param[index + 1:].trim().to_owned()
      // 默认值不属于类型注解
      let tail = match raw.find("=") {
        Some(eq) => raw[:eq].trim().to_owned()
        None => raw
      }
      // 复合类型（union / 交叉 / 泛型 / 函数/对象类型等）无法安全映射，一律落 unknown
      if tail.contains("|") ||
        tail.contains("&") ||
        tail.contains("<") ||
        tail.contains(">") ||
        tail.contains("(") ||
        tail.contains(")") ||
        tail.contains("{") ||
        tail.contains("}") ||
        tail.contains(",") ||
        tail.contains("?") {
        "unknown"
      } else if tail.has_suffix("[]") {
        "array"
      } else if tail == "string" {
        "string"
      } else if tail == "number" {
        "number"
      } else if tail == "boolean" {
        "boolean"
      } else {
        "unknown"
      }
    }
    None => "unknown"
  }
}

///|
fn ir_param_name(param : String) -> String {
  let trimmed = param.trim().to_owned()
  let head = match trimmed.find(":") {
    Some(index) => trimmed[:index].to_owned()
    None => trimmed
  }
  let no_default = match head.find("=") {
    Some(index) => head[:index].to_owned()
    None => head
  }
  let no_optional = match no_default.find("?") {
    Some(index) => no_default[:index].to_owned()
    None => no_default
  }
  no_optional.trim().to_owned()
}

///|
fn ir_param_json(
  name : String,
  ts_type : String,
  optional : Bool,
  rest : Bool,
) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["name"] = Json::string(name)
  obj["ts_type"] = Json::string(ts_type)
  obj["optional"] = Json::boolean(optional)
  obj["rest"] = Json::boolean(rest)
  Json::object(obj)
}

///|
fn ir_untyped_json(location : String, reason : String) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["where"] = Json::string(location)
  obj["reason"] = Json::string(reason)
  Json::object(obj)
}

///|
fn ir_split_params(params_text : String) -> Array[String] {
  let out : Array[String] = []
  for piece in params_text.split(",") {
    let trimmed = piece.trim()
    if !trimmed.is_empty() {
      out.push(trimmed.to_owned())
    }
  }
  out
}

///|
fn ir_parse_params(
  params_text : String,
  unit : String,
  owner : String,
  untyped : Array[Json],
  names_only : Bool,
) -> Array[Json] {
  let params : Array[Json] = []
  for raw in ir_split_params(params_text) {
    if names_only {
      // 箭头函数参数名：去掉类型注解/默认值后再清洗，避免 `text: string` 变成 `text__string`
      let name = ir_param_name(raw)
      params.push(ir_param_json(ir_sanitize(name), "unknown", false, false))
    } else {
      let rest = raw.has_prefix("...")
      let name = ir_param_name(raw)
      let ts_type = ir_infer_type(raw)
      if ts_type == "unknown" {
        untyped.push(
          ir_untyped_json(unit + ":" + owner + "/" + name, "type-unknown"),
        )
      }
      params.push(
        ir_param_json(ir_sanitize(name), ts_type, raw.contains("?"), rest),
      )
    }
  }
  params
}

///|
fn ir_export_json(
  name : String,
  kind : String,
  file : String,
  line : Int32,
  params : Array[Json],
  returns : String,
  is_async : Bool,
) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["name"] = Json::string(name)
  obj["kind"] = Json::string(kind)
  obj["file"] = Json::string(file)
  obj["line"] = Json::number(line.to_double())
  obj["params"] = Json::array(params)
  obj["returns"] = Json::string(returns)
  obj["is_async"] = Json::boolean(is_async)
  obj["is_generator"] = Json::boolean(false)
  obj["type_params"] = Json::array([])
  obj["raises"] = Json::array([])
  Json::object(obj)
}

///|
fn ir_method_json(name : String, params : Array[Json]) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["name"] = Json::string(name)
  obj["params"] = Json::array(params)
  obj["returns"] = Json::string("unknown")
  obj["is_async"] = Json::boolean(false)
  Json::object(obj)
}

///|
/// 提取 bridge IR（BI-01…BI-06）。`moon_version` 由调用方运行时探测后传入。
pub fn extract_ir(
  unit~ : String,
  entry~ : String,
  source~ : String,
  moon_version~ : String,
) -> String {
  let exports : Array[Json] = []
  let classes : Array[Json] = []
  let untyped : Array[Json] = []
  let lines : Array[String] = []
  for line in source.split("\n") {
    lines.push(line.to_owned())
  }
  let mut i = 0
  while i < lines.length() {
    let line = lines[i].trim_start().to_owned()
    let line_no = i + 1
    if line.has_prefix("export ") && line.contains("function ") {
      let is_async = line.has_prefix("export async function ")
      let prefix = if is_async {
        "export async function "
      } else {
        "export function "
      }
      if line.has_prefix(prefix) {
        let rest = line[prefix.length():].to_owned()
        match rest.find("(") {
          Some(open) => {
            let name = ir_sanitize(rest[:open].trim().to_owned())
            let after_open = rest[open + 1:].to_owned()
            // 参数可能跨行：拼接到 `)` 为止
            let sig = StringBuilder()
            let mut j = i
            let mut done = false
            while j < lines.length() && !done {
              let segment = if j == i { after_open } else { lines[j] }
              match segment.find(")") {
                Some(close) => {
                  sig.write_string(segment[:close].to_owned())
                  done = true
                }
                None => {
                  sig.write_string(segment)
                  sig.write_string(" ")
                  j = j + 1
                }
              }
            }
            let params_text = sig.to_string()
            let params = ir_parse_params(
              params_text, unit, name, untyped, false,
            )
            let full_sig = line[:open + 1].to_owned() + params_text
            let returns = if full_sig.contains(": number") ||
              full_sig.contains(":number") {
              "number"
            } else {
              "unknown"
            }
            exports.push(
              ir_export_json(
                name, "function", entry, line_no, params, returns, is_async,
              ),
            )
          }
          None => ()
        }
      }
    } else if line.has_prefix("export const ") {
      let rest = line["export const ".length():].to_owned()
      match rest.find("=") {
        Some(eq) => {
          let name = ir_sanitize(rest[:eq].trim().to_owned())
          let rhs = rest[eq + 1:].trim().to_owned()
          let is_async = rhs.has_prefix("async ")
          let after_async = if is_async {
            rhs["async ".length():].to_owned()
          } else {
            rhs
          }
          if after_async.has_prefix("(") {
            match after_async.find(")") {
              Some(close) => {
                let tail = after_async[close + 1:].trim().to_owned()
                if tail.has_prefix("=>") {
                  let params_text = after_async[1:close].to_owned()
                  let params = ir_parse_params(
                    params_text, unit, name, untyped, true,
                  )
                  exports.push(
                    ir_export_json(
                      name, "function", entry, line_no, params, "unknown", is_async,
                    ),
                  )
                  untyped.push(
                    ir_untyped_json(unit + ":" + name, "arrow-params-untyped"),
                  )
                }
              }
              None => ()
            }
          }
        }
        None => ()
      }
    } else if line.has_prefix("export class ") && line.contains("{") {
      match line.find("{") {
        Some(brace) => {
          let name = ir_sanitize(
            line["export class ".length():brace].trim().to_owned(),
          )
          let ctor_items : Array[Json] = []
          let methods : Array[Json] = []
          let mut j = i + 1
          let mut ended = false
          while j < lines.length() && !ended {
            let body_line = lines[j]
            let trimmed = body_line.trim_start().to_owned()
            if trimmed.is_empty() {
              j = j + 1
              continue
            }
            if body_line.trim_end().to_owned() == "}" {
              ended = true
              j = j + 1
              continue
            }
            if trimmed.has_prefix("constructor") {
              match trimmed.find("(") {
                Some(open) =>
                  match trimmed.find(")") {
                    Some(close) => {
                      let ctor_params = ir_parse_params(
                        trimmed[open + 1:close].to_owned(),
                        unit,
                        name,
                        untyped,
                        false,
                      )
                      for param in ctor_params {
                        ctor_items.push(param)
                      }
                    }
                    None => ()
                  }
                None => ()
              }
            } else if body_line.has_prefix("  ") &&
              !body_line.has_prefix("   ") &&
              trimmed.contains("(") &&
              trimmed.contains(")") &&
              trimmed.contains("{") {
              match trimmed.find("(") {
                Some(open) =>
                  match trimmed.find(")") {
                    Some(close) => {
                      let method_name = ir_sanitize(trimmed[:open].to_owned())
                      if method_name != "constructor" {
                        let params = ir_parse_params(
                          trimmed[open + 1:close].to_owned(),
                          unit,
                          method_name,
                          untyped,
                          false,
                        )
                        methods.push(ir_method_json(method_name, params))
                      }
                    }
                    None => ()
                  }
                None => ()
              }
            }
            j = j + 1
          }
          let class_obj : Map[String, Json] = Map([])
          class_obj["name"] = Json::string(name)
          class_obj["file"] = Json::string(entry)
          class_obj["line"] = Json::number(line_no.to_double())
          class_obj["constructor"] = Json::array(ctor_items)
          class_obj["methods"] = Json::array(methods)
          classes.push(Json::object(class_obj))
          i = j
          continue
        }
        None => ()
      }
    }
    i = i + 1
  }
  let ir : Map[String, Json] = Map([])
  ir["schema"] = Json::string("moonbit-anything/bridge-ir@1")
  ir["unit"] = Json::string(unit)
  let src : Map[String, Json] = Map([])
  src["lang"] = Json::string(if entry.has_suffix(".ts") { "ts" } else { "js" })
  src["entry"] = Json::string(entry)
  src["files"] = Json::array([Json::string(entry)])
  ir["source"] = Json::object(src)
  let parser : Map[String, Json] = Map([])
  parser["name"] = Json::string("moonbit-text-extractor")
  parser["version"] = Json::string("0.1.0")
  ir["parser"] = Json::object(parser)
  let toolchain : Map[String, Json] = Map([])
  toolchain["moon"] = Json::string(moon_version)
  ir["toolchain"] = Json::object(toolchain)
  ir["exports"] = Json::array(exports)
  ir["classes"] = Json::array(classes)
  ir["errors"] = Json::array([])
  ir["untyped"] = Json::array(untyped)
  Json::object(ir).stringify(indent=2)
}
