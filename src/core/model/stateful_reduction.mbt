///|
/// IP-30 / RD-12…RD-15：stateful（`kind=stateful`）计划归约。
/// 候选 = 状态项数组（`ctor`/`method`）；`reduction@1` 顶层带 `kind:"stateful"`，
/// `source`/`reduced`/`steps[].candidate` 为 `{"items":[{op,class|handle/method,args}]}`
/// （只保留功能字段，不含 id/from/variant；候选计划重新编号 `c9990…`，满足 RF-10 / RF-48）。

///|
fn stateful_reduction_field(input : Json, key : String) -> String {
  match input {
    Object(map) =>
      match map.get(key) {
        Some(String(text)) => text
        _ => ""
      }
    _ => ""
  }
}

///|
fn stateful_reduction_args_of(input : Json) -> Json {
  match input {
    Object(map) =>
      match map.get("args") {
        Some(Array(items)) => {
          let copy : Array[Json] = []
          for item in items {
            copy.push(item)
          }
          Json::array(copy)
        }
        _ => Json::array([])
      }
    _ => Json::array([])
  }
}

///|
/// 归约结果里的单项 JSON：`{op, class|handle+method, args}`。
pub fn stateful_reduce_item_json(action : StatefulAction) -> Json {
  let out : Map[String, Json] = Map([])
  out["op"] = Json::string(action.kind())
  let input = action.input()
  if ActionKind::parse(action.kind()) is Some(Ctor) {
    out["class"] = Json::string(stateful_reduction_field(input, "class"))
  } else {
    out["handle"] = Json::string(stateful_reduction_field(input, "handle"))
    out["method"] = Json::string(stateful_reduction_field(input, "method"))
  }
  out["args"] = stateful_reduction_args_of(input)
  Json::object(out)
}

///|
fn stateful_reduce_items_json(items : Array[StatefulAction]) -> Json {
  let list : Array[Json] = []
  for action in items {
    list.push(stateful_reduce_item_json(action))
  }
  let out : Map[String, Json] = Map([])
  out["items"] = Json::array(list)
  Json::object(out)
}

///|
/// RD-13：为候选状态项数组构造 `kind=stateful` 计划文本（id `c9990…`，unit/target 取录制 header）。
/// 空候选 → `InvalidFormat`（不会发出空计划）。
pub fn stateful_reduce_plan_text(
  header_line : String,
  items : Array[StatefulAction],
) -> String raise EngineError {
  if items.length() == 0 {
    raise error_invalid_format("stateful-reduce", "候选计划项不能为空")
  }
  let header = parse_header(header_line)
  let items_json : Array[Json] = []
  let mut index = 0
  while index < items.length() {
    let action = items[index]
    let input = action.input()
    let item : Map[String, Json] = Map([])
    item["id"] = Json::string("c" + (9990 + index).to_string())
    item["kind"] = Json::string("stateful")
    item["op"] = Json::string(action.kind())
    if ActionKind::parse(action.kind()) is Some(Ctor) {
      item["class"] = Json::string(stateful_reduction_field(input, "class"))
    } else {
      item["handle"] = Json::string(stateful_reduction_field(input, "handle"))
      item["method"] = Json::string(stateful_reduction_field(input, "method"))
    }
    item["args"] = stateful_reduction_args_of(input)
    items_json.push(Json::object(item))
    index = index + 1
  }
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/input-set@1")
  root["unit"] = Json::string(header.unit())
  root["target"] = Json::string(header.target())
  root["items"] = Json::array(items_json)
  Json::object(root).stringify()
}

///|
/// 读取某项的 `args`（返回副本）。
pub fn stateful_reduce_item_args(action : StatefulAction) -> Array[Json] {
  let out : Array[Json] = []
  match action.input() {
    Object(map) =>
      match map.get("args") {
        Some(Array(items)) =>
          for item in items {
            out.push(item)
          }
        _ => ()
      }
    _ => ()
  }
  out
}

///|
/// 替换第 index 项的 `args`（越界返回副本）。
pub fn stateful_reduce_with_args(
  items : Array[StatefulAction],
  index : Int32,
  args : Array[Json],
) -> Array[StatefulAction] {
  let out : Array[StatefulAction] = []
  let mut i = 0
  while i < items.length() {
    if i == index {
      let action = items[i]
      let updated : Map[String, Json] = Map([])
      match action.input() {
        Object(map) =>
          for entry in map {
            if entry.0 != "args" {
              updated[entry.0] = entry.1
            }
          }
        _ => ()
      }
      updated["args"] = Json::array(args)
      out.push(
        StatefulAction(action.id(), action.kind(), Json::object(updated)),
      )
    } else {
      out.push(items[i])
    }
    i = i + 1
  }
  out
}

///|
/// 删除第 index 项（越界返回副本）。
pub fn stateful_reduce_drop_item(
  items : Array[StatefulAction],
  index : Int32,
) -> Array[StatefulAction] {
  let out : Array[StatefulAction] = []
  let mut i = 0
  while i < items.length() {
    if i != index {
      out.push(items[i])
    }
    i = i + 1
  }
  out
}

///|
/// RD-14：两侧 observed 是否分歧——按行成对比较 `expect`（`expects_differ`）；行数不等/缺 expect 视为分歧。
pub fn stateful_plan_diverges(
  original_lines : Array[String],
  port_lines : Array[String],
  tolerance? : Double,
  strict? : Bool,
) -> Bool {
  if original_lines.length() != port_lines.length() {
    return true
  }
  let mut i = 1
  while i < original_lines.length() {
    match
      (
        expect_of_observed_line(original_lines[i]),
        expect_of_observed_line(port_lines[i]),
      ) {
      (Some(a), Some(b)) =>
        match (tolerance, strict) {
          (Some(tol), Some(is_strict)) =>
            if expects_differ(a, b, tolerance=tol, strict=is_strict) {
              return true
            }
          (Some(tol), None) =>
            if expects_differ(a, b, tolerance=tol) {
              return true
            }
          (None, Some(is_strict)) =>
            if expects_differ(a, b, strict=is_strict) {
              return true
            }
          (None, None) => if expects_differ(a, b) { return true }
        }
      _ => return true
    }
    i = i + 1
  }
  false
}

///|
/// RD-15：`reduction@1` 的 stateful 形状（顶层 `kind:"stateful"`）。
pub fn stateful_reduction_json(
  unit~ : String,
  source_items~ : Array[StatefulAction],
  reduced_items~ : Array[StatefulAction],
  diverges~ : Bool,
  confirmed~ : Bool,
  evaluations~ : Int32,
  budget~ : Int32,
  budget_exhausted~ : Bool,
  steps~ : Array[(String, Array[StatefulAction], Bool)],
) -> Json {
  let step_items : Array[Json] = []
  for step in steps {
    let item : Map[String, Json] = Map([])
    item["phase"] = Json::string(step.0)
    item["candidate"] = stateful_reduce_items_json(step.1)
    item["diverges"] = Json::boolean(step.2)
    step_items.push(Json::object(item))
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/reduction@1")
  top["kind"] = Json::string("stateful")
  top["unit"] = Json::string(unit)
  top["source"] = stateful_reduce_items_json(source_items)
  top["reduced"] = stateful_reduce_items_json(reduced_items)
  top["diverges"] = Json::boolean(diverges)
  top["confirmed"] = Json::boolean(confirmed)
  top["evaluations"] = Json::number(evaluations.to_double())
  top["budget"] = Json::number(budget.to_double())
  top["budget_exhausted"] = Json::boolean(budget_exhausted)
  top["steps"] = Json::array(step_items)
  Json::object(top)
}
