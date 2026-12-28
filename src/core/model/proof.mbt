///|
/// W187 / CS-188 / ADR-0019：`prove` 的纯函数层——把评估结论、行为义务、契约与构建证据
/// 汇总裁决为 `proof@1`（`proven` / `not_proven` / `fail`）。
/// 硬条件：契约已签名且校验通过、评估非 fail/error、`obligations` 无 `unproven`（含 `build` 义务）。

///|
/// 证明报告：字段顺序 json, verdict, not_proven。
pub struct ProofReport(Json, String, Array[String])

///|
pub fn ProofReport::json(self : ProofReport) -> Json {
  self.0
}

///|
pub fn ProofReport::verdict(self : ProofReport) -> String {
  self.1
}

///|
pub fn ProofReport::not_proven(self : ProofReport) -> Array[String] {
  self.2
}

///|
fn push_unless_prefixed(
  list : Array[String],
  prefix : String,
  line : String,
) -> Unit {
  let mut present = false
  for existing in list {
    if existing.has_prefix(prefix) {
      present = true
    }
  }
  if !present {
    list.push(line)
  }
}

///|
pub fn build_proof_report(
  unit~ : String,
  target~ : String,
  evaluation~ : Evaluation,
  obligations~ : ObligationsReport,
  contract_signed~ : Bool,
  build~ : BuildEvidence,
  evidence_refs~ : Array[String],
  moon_version~ : String,
  mbt_any_version~ : String,
) -> ProofReport {
  let ev_text = evaluation.verdict().to_string()
  let ev_failed = ev_text == "fail" || ev_text == "error"
  let build_failed = build.checked() && !build.ok()
  let verdict = if ev_failed || build_failed {
    "fail"
  } else if obligations.unproven() == 0 &&
    contract_signed &&
    build.checked() &&
    build.ok() {
    "proven"
  } else {
    "not_proven"
  }
  let not_proven_lines : Array[String] = []
  if verdict != "proven" {
    for line in obligations.unproven_lines() {
      not_proven_lines.push(line)
    }
    if !contract_signed {
      push_unless_prefixed(
        not_proven_lines, "contract：", "contract：未签名或缺少 contract.json",
      )
    }
    if !build.checked() {
      push_unless_prefixed(
        not_proven_lines, "build：", "build：端口构建/测试：未执行（未声明端口包；--port 或 manifest.port 可提供）",
      )
    } else if !build.ok() {
      let detail = if build.detail() == "" {
        "构建/测试失败"
      } else {
        build.detail()
      }
      push_unless_prefixed(not_proven_lines, "build：", "build：" + detail)
    }
    if ev_failed {
      not_proven_lines.push(
        "评估 verdict=" +
        ev_text +
        "（硬失败；先运行 diff/gate --json 查看差异明细）",
      )
    }
  }
  let np_json : Array[Json] = []
  for line in not_proven_lines {
    np_json.push(Json::string(line))
  }
  let obligations_summary : Map[String, Json] = Map([])
  obligations_summary["proven"] = Json::number(obligations.proven().to_double())
  obligations_summary["unproven"] = Json::number(
    obligations.unproven().to_double(),
  )
  obligations_summary["excluded"] = Json::number(
    obligations.excluded().to_double(),
  )
  let build_obj : Map[String, Json] = Map([])
  build_obj["checked"] = Json::boolean(build.checked())
  build_obj["ok"] = Json::boolean(build.ok())
  build_obj["target"] = Json::string(build.target())
  if build.detail() != "" {
    build_obj["detail"] = Json::string(build.detail())
  }
  let refs_json : Array[Json] = []
  for item_ref in evidence_refs {
    refs_json.push(Json::string(item_ref))
  }
  let toolchain : Map[String, Json] = Map([])
  toolchain["moon"] = Json::string(moon_version)
  toolchain["mbt_any"] = Json::string(mbt_any_version)
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/proof@1")
  root["unit"] = Json::string(unit)
  root["target"] = Json::string(target)
  root["verdict"] = Json::string(verdict)
  root["not_proven"] = Json::array(np_json)
  root["obligations"] = Json::object(obligations_summary)
  root["build"] = Json::object(build_obj)
  root["evidence_refs"] = Json::array(refs_json)
  root["toolchain"] = Json::object(toolchain)
  ProofReport(Json::object(root), verdict, not_proven_lines)
}
