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
  kind? : RecordingKind,
  target? : String,
  strict? : Bool,
  float_tolerance? : String,
  port? : String,
  contract_signed? : Bool,
  accepted_known_diffs? : Int32,
  unproven_obligations? : Int32,
) -> Array[NextStep] {
  let steps : Array[NextStep] = []
  let dir_arg = if dir == "" { "" } else { " --dir " + dir }
  let target_arg = match target {
    Some(value) => " --target " + value
    None => ""
  }
  // W111 / CS-116：next --strict 时，接受 --strict 的建议命令（diff/gate/fuzz/reduce）同样带 --strict，
  // 保证“按建议运行”与 next 当时的严格评估同语义；record 补录命令不接受 --strict（不带）
  let strict_arg = match strict {
    Some(true) => " --strict"
    _ => ""
  }
  // W112 / CS-117：next 显式传 --float-tolerance 时，接受容差的建议命令（diff/gate/fuzz/reduce）同样带该值；
  // record 补录命令不接受 --float-tolerance（不带）
  let tolerance_arg = match float_tolerance {
    Some(value) =>
      if value.trim().is_empty() {
        ""
      } else {
        " --float-tolerance " + value.trim().to_owned()
      }
    None => ""
  }
  // W125 / CS-130：next 显式传 --port 时，gate 建议命令透传实际值；否则 declare-port 仍用占位符
  let port_arg = match port {
    Some(value) =>
      if value.trim().is_empty() {
        ""
      } else {
        " --port " + value.trim().to_owned()
      }
    None => ""
  }
  let declare_port_arg = if port_arg == "" {
    " --port <port-dir>"
  } else {
    port_arg
  }
  // W138 / CS-143：next 评估时按 known-diffs 豁免条数接受豁免，diff/gate 建议命令同样带 --accept-known-diffs N
  let accepted_arg = match accepted_known_diffs {
    Some(n) => if n > 0 { " --accept-known-diffs " + n.to_string() } else { "" }
    None => ""
  }
  let recording_kind = match kind {
    Some(value) => value
    None => RecordingCall
  }
  let call_inputs_command = "moonbit-anything record " +
    unit +
    dir_arg +
    " --inputs <input-set.json> --entry <entry> --observed " +
    dir +
    "/observed.jsonl" +
    target_arg
  let observed_command = "moonbit-anything record " +
    unit +
    dir_arg +
    " --observed " +
    dir +
    "/observed.jsonl --entry <entry>"
  let http_proxy_command = "moonbit-anything record " +
    unit +
    dir_arg +
    " --http-proxy --save-cases --synthetic --entry <original-entry> --observed " +
    dir +
    "/observed.jsonl" +
    target_arg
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
        "moonbit-anything diff " +
        unit +
        dir_arg +
        target_arg +
        tolerance_arg +
        strict_arg +
        accepted_arg +
        " --json",
      ),
    )
  } else if verdict == "fail" {
    steps.push(
      NextStep(
        "review-diff",
        "存在行为差异：先看差异明细（kind/path/expected/actual/loc）",
        "moonbit-anything diff " +
        unit +
        dir_arg +
        target_arg +
        tolerance_arg +
        strict_arg +
        accepted_arg,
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
        "/reduction.json --per-input 2" +
        target_arg +
        tolerance_arg +
        strict_arg,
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
        "/fuzz-plan.json --original <original-entry> --port <port-entry> --per-input 2" +
        target_arg +
        tolerance_arg +
        strict_arg,
      ),
    )
  }
  if has_np("错误分支") {
    let reason = match recording_kind {
      RecordingStateful =>
        "错误分支未被录制覆盖（或无法计算）：stateful 录制不支持输入集（input-set）驱动；把 ctor/method 失败响应（expect.err）补录到 observed.jsonl 后 record --observed"
      RecordingHttp =>
        "错误分支未被录制覆盖（或无法计算）：用 record --http-proxy 补录 HTTP 错误分支（合成数据需 --save-cases --synthetic）"
      RecordingCall =>
        "错误分支未被录制覆盖（或无法计算）：补录带 expect.error 的失败路径（CLI 用 --inputs；HTTP 用 --http-proxy）"
    }
    let command = match recording_kind {
      RecordingHttp => http_proxy_command
      RecordingStateful => observed_command
      RecordingCall => call_inputs_command
    }
    steps.push(NextStep("record-error-branches", reason, command))
  }
  if has_np("未覆盖输入维度") {
    let reason = match recording_kind {
      RecordingStateful =>
        "输入维度未覆盖：stateful 录制不支持输入集（input-set）驱动；在 observed.jsonl 补录覆盖维度的 ctor/method 后再 record --observed"
      RecordingHttp =>
        "输入维度未覆盖：HTTP 录制维度由请求/头部构成；用 record --http-proxy 补录不同 headers/url 的请求"
      RecordingCall =>
        "输入维度（argv/stdin/env）未覆盖：用 input-set@1 补覆盖各维度的输入后重新录制"
    }
    let command = match recording_kind {
      RecordingHttp => http_proxy_command
      RecordingStateful => observed_command
      RecordingCall => call_inputs_command
    }
    steps.push(NextStep("cover-dimensions", reason, command))
  }
  if has_np("未校验观测面") {
    let reason = match recording_kind {
      RecordingStateful =>
        "观测面（expect.ok/err）未覆盖：在 observed.jsonl 补录对应返回/错误响应后再 record --observed"
      RecordingHttp =>
        "观测面（status/headers/body）未校验：用 record --http-proxy 重新捕获（合成数据 --save-cases --synthetic 保留明文 body）"
      RecordingCall =>
        "观测面（files/exit/stdout/stderr/http）未校验：在录制中纳入对应 expect 面后重新验证"
    }
    let command = match recording_kind {
      RecordingHttp => http_proxy_command
      RecordingStateful => observed_command
      RecordingCall => call_inputs_command
    }
    steps.push(NextStep("cover-surfaces", reason, command))
  }
  if !port_declared || has_np("端口构建/测试：未执行") {
    steps.push(
      NextStep(
        "declare-port",
        "gate 未执行构建/测试证据：声明 manifest.port 或传 --port <port-dir>（HTTP 端口可用 --replay <port-entry>）",
        "moonbit-anything gate " +
        unit +
        dir_arg +
        declare_port_arg +
        target_arg +
        tolerance_arg +
        strict_arg +
        accepted_arg,
      ),
    )
  }
  match contract_signed {
    Some(false) =>
      steps.push(
        NextStep(
          "sign-contract",
          "录制完整性未签名或校验失败（contract.json 缺失/不匹配）：用 contract --write 重新签名",
          "moonbit-anything contract " + unit + dir_arg + " --write",
        ),
      )
    _ => ()
  }
  // W190 / CS-196：仍有未证明行为义务时，给出只读查看缺口并补齐的建议（与 prove 硬条件对齐）
  match unproven_obligations {
    Some(count) =>
      if count > 0 {
        steps.push(
          NextStep(
            "close-obligations",
            "行为义务仍有 " +
            count.to_string() +
            " 条未证明：先运行 obligations 查看逐条缺口（维度/观测面/fuzz/契约/构建），补齐后再 prove",
            "moonbit-anything obligations " +
            unit +
            dir_arg +
            target_arg +
            strict_arg +
            " --json",
          ),
        )
      }
    None => ()
  }
  if steps.length() == 0 {
    steps.push(
      NextStep(
        "confirm-gate",
        "当前证据未列出缺口：用 gate 做最终裁决（构建/测试与契约在当次执行时复核）",
        "moonbit-anything gate " +
        unit +
        dir_arg +
        port_arg +
        target_arg +
        tolerance_arg +
        strict_arg +
        accepted_arg,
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
