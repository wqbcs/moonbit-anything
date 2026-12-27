///|
/// RD-02：归约输入 = 计划项的 argv + stdin（fuzz 计划只变异这两项；cwd/env 不参与归约）。
/// 字段顺序：argv, stdin
pub struct ReduceInput(Array[String], String)

///|
pub fn ReduceInput::new(argv : Array[String], stdin : String) -> ReduceInput {
  ReduceInput(argv, stdin)
}

///|
pub fn ReduceInput::argv(self : ReduceInput) -> Array[String] {
  self.0
}

///|
pub fn ReduceInput::stdin_text(self : ReduceInput) -> String {
  self.1
}

///|
/// RD-02：删掉一个 argv 元素（越界返回副本）
pub fn drop_argv(input : ReduceInput, index : Int32) -> ReduceInput {
  let out : Array[String] = []
  let argv = input.argv()
  let mut i = 0
  while i < argv.length() {
    if i != index {
      out.push(argv[i])
    }
    i = i + 1
  }
  ReduceInput::new(out, input.stdin_text())
}

///|
/// RD-02：替换第 index 个 argv 元素（越界返回副本）
pub fn replace_argv_arg(
  input : ReduceInput,
  index : Int32,
  text : String,
) -> ReduceInput {
  let out : Array[String] = []
  let argv = input.argv()
  let mut i = 0
  while i < argv.length() {
    if i == index {
      out.push(text)
    } else {
      out.push(argv[i])
    }
    i = i + 1
  }
  ReduceInput::new(out, input.stdin_text())
}

///|
/// RD-02：替换 stdin 文本
pub fn with_stdin(input : ReduceInput, text : String) -> ReduceInput {
  ReduceInput::new(input.argv(), text)
}

///|
/// RD-03：为单个候选输入构造 input-set 计划文本（单条 item，id=`c9999`，满足 RF-10）。
/// header 取记录的 header 行（unit/target 与录制一致）。
/// W67 / CS-72：可选 `cwd`/`env` 透传到计划项（非默认 `cwd` ≠ `.`、非空 `env` 按 key 排序），
/// 使带自定义执行环境的录制在归约候选评估中保持原环境（不参与归约输入本身）。
pub fn reduce_plan_text(
  header_line : String,
  input : ReduceInput,
  cwd? : String,
  env? : Map[String, String],
) -> String raise EngineError {
  let header = parse_header(header_line)
  let item : Map[String, Json] = Map([])
  item["id"] = Json::string("c9999")
  let argv_json : Array[Json] = []
  for arg in input.argv() {
    argv_json.push(Json::string(arg))
  }
  item["argv"] = Json::array(argv_json)
  item["stdin"] = Json::string(input.stdin_text())
  match cwd {
    Some(text) =>
      if !text.is_empty() && text != "." {
        item["cwd"] = Json::string(text)
      }
    None => ()
  }
  match env {
    Some(map) =>
      if map.length() > 0 {
        let keys : Array[String] = []
        for entry in map {
          keys.push(entry.0)
        }
        keys.sort()
        let env_json : Map[String, Json] = Map([])
        for key in keys {
          env_json[key] = Json::string(map[key])
        }
        item["env"] = Json::object(env_json)
      }
    None => ()
  }
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/input-set@1")
  root["unit"] = Json::string(header.unit())
  root["target"] = Json::string(header.target())
  root["items"] = Json::array([Json::object(item)])
  Json::object(root).stringify()
}

///|
/// RD-04：从 plan observed 行（`{"t":"call","id":...,"expect":{...}}`）取 `expect`；
/// 解析失败或缺少 expect 返回 None。
pub fn expect_of_observed_line(line : String) -> Json? {
  let value = @json.parse(line.clamped_view()) catch { _ => return None }
  match value {
    Object(map) => map.get("expect")
    _ => None
  }
}

///|
/// RD-04：两侧 `expect` 是否有差异（复用 `compare_json` 的全部比较规则）。
pub fn expects_differ(
  original_expect : Json,
  port_expect : Json,
  tolerance? : Double,
  strict? : Bool,
) -> Bool {
  match (tolerance, strict) {
    (Some(tol), Some(is_strict)) =>
      compare_json(
        original_expect,
        port_expect,
        strict=is_strict,
        tolerance=tol,
      ).length() >
      0
    (Some(tol), None) =>
      compare_json(original_expect, port_expect, tolerance=tol).length() > 0
    (None, Some(is_strict)) =>
      compare_json(original_expect, port_expect, strict=is_strict).length() > 0
    (None, None) => compare_json(original_expect, port_expect).length() > 0
  }
}

///|
fn reduce_input_json(input : ReduceInput) -> Json {
  let obj : Map[String, Json] = Map([])
  let argv_json : Array[Json] = []
  for arg in input.argv() {
    argv_json.push(Json::string(arg))
  }
  obj["argv"] = Json::array(argv_json)
  obj["stdin"] = Json::string(input.stdin_text())
  Json::object(obj)
}

///|
/// RD-05：`reduction@1` 结果 JSON（候选、独立确认、预算、逐步证据）。
/// `steps` 为 (phase, candidate, diverges) 列表；`diverges == true` 即该候选被接受。
pub fn reduction_json(
  unit~ : String,
  source~ : ReduceInput,
  reduced~ : ReduceInput,
  diverges~ : Bool,
  confirmed~ : Bool,
  evaluations~ : Int32,
  budget~ : Int32,
  budget_exhausted~ : Bool,
  steps~ : Array[(String, ReduceInput, Bool)],
) -> Json {
  let step_items : Array[Json] = []
  for step in steps {
    let item : Map[String, Json] = Map([])
    item["phase"] = Json::string(step.0)
    item["candidate"] = reduce_input_json(step.1)
    item["diverges"] = Json::boolean(step.2)
    step_items.push(Json::object(item))
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/reduction@1")
  top["unit"] = Json::string(unit)
  top["source"] = reduce_input_json(source)
  top["reduced"] = reduce_input_json(reduced)
  top["diverges"] = Json::boolean(diverges)
  top["confirmed"] = Json::boolean(confirmed)
  top["evaluations"] = Json::number(evaluations.to_double())
  top["budget"] = Json::number(budget.to_double())
  top["budget_exhausted"] = Json::boolean(budget_exhausted)
  top["steps"] = Json::array(step_items)
  Json::object(top)
}
