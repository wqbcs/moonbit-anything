///|
/// 为一个 action 生成变异输入项（docs/03-spec/recording-format.md RF-32 的 input-set 格式）
fn plan_item(
  case_id : String,
  index : Int32,
  variant : Int32,
  argv : Array[String],
  stdin : String,
) -> Json {
  let item : Map[String, Json] = Map([])
  // 观测 id 必须满足 RF-10（`c` + ≥4 位十进制）：用 9000+ 独立号段，避免与录制冲突
  let number = 9000 + index * 10 + variant
  let mut digits = number.to_string()
  while digits.length() < 4 {
    digits = "0" + digits
  }
  item["id"] = Json::string("c" + digits)
  item["from"] = Json::string(case_id)
  item["kind"] = Json::string("argv")
  let mutated_argv : Array[Json] = []
  for arg in argv {
    mutated_argv.push(Json::string(mutate(arg, variant)))
  }
  item["argv"] = Json::array(mutated_argv)
  item["stdin"] = Json::string(mutate(stdin, variant))
  item["variant"] = Json::number(variant.to_double())
  Json::object(item)
}

///|
/// 生成 fuzz 计划（纯函数）：对录制里每个 `call` 的 argv/stdin 做确定性变异，
/// 产出 RF-32 的 input-set JSON 文本。执行侧（跑两侧程序）不在本函数内。
/// 仅支持 `call` 录制：遇到 `t=http`/`ctor`/`method` 明确报 `InvalidFormat`（不静默产出无意义的 argv 变体）。
pub fn build_fuzz_plan(
  expected : Array[String],
  per_input~ : Int32,
) -> String raise EngineError {
  if expected.length() == 0 {
    raise error_invalid_format("recording", "录制不能为空")
  }
  if per_input <= 0 {
    raise error_usage("--per-input 必须 >= 1")
  }
  let header = parse_header(expected[0])
  let items : Array[Json] = []
  let mut index = 1
  while index < expected.length() {
    let value = @json.parse(expected[index].clamped_view()) catch {
      _ => raise error_invalid_format("action", "不是合法 JSON")
    }
    match value {
      Object(map) => {
        let kind = match map.get("t") {
          Some(String(text)) => text
          _ => ""
        }
        if kind != "call" {
          raise error_invalid_format(
            "fuzz",
            "fuzz 仅支持 call 录制（遇到 t=\{kind}；HTTP/stateful 输入变异尚未支持）",
          )
        }
        let id = match map.get("id") {
          Some(String(text)) => text
          _ => ""
        }
        if id != "" {
          let input = match map.get("input") {
            Some(Object(obj)) => obj
            _ => Map([])
          }
          let argv : Array[String] = []
          match input.get("argv") {
            Some(Array(values)) =>
              for item in values {
                match item {
                  String(text) => argv.push(text)
                  _ => ()
                }
              }
            _ => ()
          }
          let stdin = match input.get("stdin") {
            Some(String(text)) => text
            _ => ""
          }
          let mut variant = 0
          while variant < per_input {
            items.push(plan_item(id, index, variant, argv, stdin))
            variant = variant + 1
          }
        }
      }
      _ => ()
    }
    index = index + 1
  }
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/input-set@1")
  root["unit"] = Json::string(header.unit())
  root["target"] = Json::string(header.target())
  root["items"] = Json::array(items)
  Json::object(root).stringify(indent=2)
}
