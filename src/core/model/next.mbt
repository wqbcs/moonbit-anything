///|
/// W23 / CS-39：`next` 的纯函数层——从当前评估证据推导确定性的下一步建议（**只给命令，不执行**）。

///|
/// 一条建议：`id`（稳定标识）、`reason`（为什么）、`command`（建议运行的命令，含占位符）。
pub struct NextStep(String, String, String)

///|
pub fn NextStep::id(self : NextStep) -> String {
  self.0
}

///|
pub fn NextStep::reason(self : NextStep) -> String {
  self.1
}

///|
pub fn NextStep::command(self : NextStep) -> String {
  self.2
}

///|
/// 建议的命令模板（占位符用尖括号；`next` 永不执行）。
pub fn plan_next_steps(
  unit~ : String,
  verdict~ : String,
  not_proven~ : Array[String],
  fuzz~ : FuzzSummary,
  port_declared~ : Bool,
  dir~ : String,
) -> Array[NextStep] {
  let steps : Array[NextStep] = []
  let dir_arg = if dir == "" { "" } else { " --dir " + dir }
  let has_np = fn(keyword : String) -> Bool {
    for line in not_proven {
      if line.contains(keyword) {
        return true
      }
    }
    false
  }
  if verdict == "error" {
    steps.push(
      NextStep(
        "fix-error",
        "当前评估为 error（diff/gate 报错），先查看 --json 错误对象并修复输入/录制",
        "moonbit-anything diff " + unit + dir_arg + " --json",
      ),
    )
  } else if verdict == "fail" {
    steps.push(
      NextStep(
        "review-diff",
        "存在行为差异：先看差异明细（kind/path/expected/actual/loc）",
        "moonbit-anything diff " + unit + dir_arg,
      ),
    )
  }
  if fuzz.mismatches() > 0 {
    steps.push(
      NextStep(
        "reduce-divergence",
        "新输入探测发现 \{fuzz.mismatches()} 处不一致：用 reduce 缩小首个分歧请求/输入",
        "moonbit-anything reduce " +
        unit +
        dir_arg +
        " --original <original-entry> --port <port-entry> --out " +
        dir +
        "/reduction.json --per-input 2",
      ),
    )
  } else if !fuzz.ran() {
    steps.push(
      NextStep(
        "run-fuzz",
        "尚未做新输入探测（not_proven 第四维为未做）：两侧跑同一变异计划并写 fuzz.json",
        "moonbit-anything fuzz " +
        unit +
        dir_arg +
        " --plan " +
        dir +
        "/fuzz-plan.json --original <original-entry> --port <port-entry> --per-input 2",
      ),
    )
  }
  if has_np("错误分支") {
    steps.push(
      NextStep(
        "record-error-branches",
        "错误分支未被录制覆盖（或无法计算）：补录带 expect.error 的失败路径（HTTP 用 --http-proxy，CLI 用 --inputs）",
        "moonbit-anything record " +
        unit +
        dir_arg +
        " --inputs <input-set.json> --entry <entry> --observed " +
        dir +
        "/observed.jsonl",
      ),
    )
  }
  if has_np("未覆盖输入维度") {
    steps.push(
      NextStep(
        "cover-dimensions",
        "输入维度（argv/stdin/env）未覆盖：用 input-set@1 补覆盖各维度的输入后重新录制",
        "moonbit-anything record " +
        unit +
        dir_arg +
        " --inputs <input-set.json> --entry <entry> --observed " +
        dir +
        "/observed.jsonl",
      ),
    )
  }
  if has_np("未校验观测面") {
    steps.push(
      NextStep(
        "cover-surfaces",
        "观测面（files/exit/stdout/stderr/http）未校验：在录制中纳入对应 expect 面后重新验证",
        "moonbit-anything record " +
        unit +
        dir_arg +
        " --inputs <input-set.json> --entry <entry> --observed " +
        dir +
        "/observed.jsonl",
      ),
    )
  }
  if !port_declared || has_np("端口构建/测试：未执行") {
    steps.push(
      NextStep(
        "declare-port",
        "gate 未执行构建/测试证据：声明 manifest.port 或传 --port <port-dir>（HTTP 端口可用 --replay <port-entry>）",
        "moonbit-anything gate " + unit + dir_arg + " --port <port-dir>",
      ),
    )
  }
  if steps.length() == 0 {
    steps.push(
      NextStep(
        "confirm-gate",
        "当前证据未列出缺口：用 gate 做最终裁决（构建/测试与契约在当次执行时复核）",
        "moonbit-anything gate " + unit + dir_arg,
      ),
    )
  }
  steps
}

///|
/// CS-39：`next@1` 机器可读形态。
pub fn next_json(
  unit~ : String,
  target~ : String,
  verdict~ : String,
  fuzz~ : FuzzSummary,
  steps~ : Array[NextStep],
) -> Json {
  let step_items : Array[Json] = []
  for step in steps {
    let item : Map[String, Json] = Map([])
    item["id"] = Json::string(step.id())
    item["reason"] = Json::string(step.reason())
    item["command"] = Json::string(step.command())
    step_items.push(Json::object(item))
  }
  let fuzz_obj : Map[String, Json] = Map([])
  fuzz_obj["ran"] = Json::boolean(fuzz.ran())
  fuzz_obj["cases"] = Json::number(fuzz.cases().to_double())
  fuzz_obj["mismatches"] = Json::number(fuzz.mismatches().to_double())
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/next@1")
  top["unit"] = Json::string(unit)
  top["target"] = Json::string(target)
  top["verdict"] = Json::string(verdict)
  top["fuzz"] = Json::object(fuzz_obj)
  top["steps"] = Json::array(step_items)
  Json::object(top)
}
