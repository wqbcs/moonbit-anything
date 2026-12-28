///|
/// IP-29 / RF-48 / DR-32：stateful（`ctor`/`method`）录制的输入变异计划项与计划回放解析。
/// 计划项形状（`input-set@1` 的 `kind=stateful` 扩展）：
///   {"id":"c9000","from":"c0001","kind":"stateful","op":"ctor","class":"TextStats","args":["\t"],"variant":0}
///   {"id":"c9010","from":"c0002","kind":"stateful","op":"method","handle":"h1","method":"add","args":["a.b.c"],"variant":0}
/// 回放复用 DR-20 的 JSON 行协议（同一端口、按项顺序发送），observed 行复用 `observed_stateful_line`。

///|
/// 计划是否含 `kind=stateful` 项（解析失败报 InvalidFormat）。
pub fn plan_is_stateful(plan_text : String) -> Bool raise EngineError {
  let parsed = @json.parse(plan_text.clamped_view()) catch {
    _ => raise error_invalid_format("plan", "不是合法 JSON")
  }
  let items_json : Array[Json] = match parsed {
    Object(map) =>
      match map.get("items") {
        Some(Array(items)) => items
        _ => raise error_invalid_format("plan", "缺少 items 数组")
      }
    _ => raise error_invalid_format("plan", "根必须是对象")
  }
  for raw in items_json {
    match raw {
      Object(map) =>
        match map.get("kind") {
          Some(String(kind)) => if kind == "stateful" { return true }
          _ => ()
        }
      _ => ()
    }
  }
  false
}

///|
fn stateful_plan_entry_field(
  id : String,
  obj : Map[String, Json],
  key : String,
  label : String,
) -> String raise EngineError {
  match obj.get(key) {
    Some(String(text)) =>
      if text.trim().is_empty() {
        raise error_invalid_format(id, label + " 不能为空")
      } else {
        text
      }
    Some(_) => raise error_invalid_format(id, label + " 必须是字符串")
    None => raise error_invalid_format(id, label + " 缺失")
  }
}

///|
/// 解析 stateful 计划（RF-48）：每项必须 `kind=stateful`、id 满足 RF-10（`c`+≥4 位数字）、
/// `op` ∈ {`ctor`,`method`}；`args` 必须是 JSON 数组（缺省 `[]`）；
/// `ctor` 需非空 `class`，`method` 需非空 `handle` 与 `method`；混入其它 kind → `InvalidFormat`。
pub fn parse_stateful_plan_actions(
  plan_text : String,
) -> Array[StatefulAction] raise EngineError {
  let parsed = @json.parse(plan_text.clamped_view()) catch {
    _ => raise error_invalid_format("plan", "不是合法 JSON")
  }
  let items_json : Array[Json] = match parsed {
    Object(map) =>
      match map.get("items") {
        Some(Array(items)) => items
        _ => raise error_invalid_format("plan", "缺少 items 数组")
      }
    _ => raise error_invalid_format("plan", "根必须是对象")
  }
  if items_json.length() == 0 {
    raise error_invalid_format("plan", "items 不能为空")
  }
  let actions : Array[StatefulAction] = []
  for raw in items_json {
    let obj = match raw {
      Object(map) => map
      _ => raise error_invalid_format("plan", "items 元素必须是对象")
    }
    let id = match obj.get("id") {
      Some(String(text)) => text
      _ => raise error_invalid_format("plan", "计划项缺少 id")
    }
    if !plan_id_valid(id) {
      raise error_invalid_format(
        "plan",
        "计划项的 id 不满足 RF-10（c+≥4 位数字）: \{id}",
      )
    }
    let kind = match obj.get("kind") {
      Some(String(text)) => text
      _ => "argv"
    }
    if kind != "stateful" {
      raise error_invalid_format(
        "plan",
        "stateful 计划只允许 kind=stateful 项（遇到 kind=\{kind}）",
      )
    }
    let op = match obj.get("op") {
      Some(String(text)) => text
      _ => ""
    }
    match ActionKind::parse(op) {
      Some(Ctor) | Some(Method) => ()
      _ =>
        raise error_invalid_format(
          id,
          "stateful 计划项 op 必须是 ctor 或 method（遇到 \{op}）",
        )
    }
    let args = match obj.get("args") {
      Some(Array(items)) => items
      Some(_) => raise error_invalid_format(id, "args 必须是数组")
      None => []
    }
    let input : Map[String, Json] = Map([])
    if ActionKind::parse(op) is Some(Ctor) {
      let class_name = stateful_plan_entry_field(id, obj, "class", "ctor.class")
      input["class"] = Json::string(class_name)
    } else {
      let handle = stateful_plan_entry_field(id, obj, "handle", "method.handle")
      let method_name = stateful_plan_entry_field(
        id, obj, "method", "method.method",
      )
      input["handle"] = Json::string(handle)
      input["method"] = Json::string(method_name)
    }
    input["args"] = Json::array(args)
    actions.push(StatefulAction(id, op, Json::object(input)))
  }
  actions
}
