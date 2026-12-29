///|
/// W185 / CS-187 / CS-192：行为义务清单（`obligations` 子命令的纯函数部分）。
/// 只从已有证据（覆盖分析、fuzz 汇总、契约校验结果）推导；无证据一律 `unproven`，不得伪造 `proven`。
/// `status` 封闭集：`proven` / `unproven` / `excluded`。

///|
/// 生成一条义务的 JSON 对象（字段顺序：id, surface, status, evidence）。
fn obligation_item(
  id : String,
  surface : String,
  status : String,
  evidence : String,
) -> Json {
  let item : Map[String, Json] = Map([])
  item["id"] = Json::string(id)
  item["surface"] = Json::string(surface)
  item["status"] = Json::string(status)
  item["evidence"] = Json::string(evidence)
  Json::object(item)
}

///|
/// 在 evidence（`(case_id, supports)`）中找首个指定 `supports` 的 case_id。
fn evidence_case_for(
  evidence : Array[(String, String)],
  supports : String,
) -> String? {
  for pair in evidence {
    if pair.1 == supports {
      return Some(pair.0)
    }
  }
  None
}

///|
/// 在 evidence 中找首个 error-branch 证据的 case_id。
fn first_error_case(evidence : Array[(String, String)]) -> String? {
  for pair in evidence {
    if pair.1.has_prefix("error-branch:") {
      return Some(pair.0)
    }
  }
  None
}

///|
/// W187 / CS-188 / ADR-0019：构建/测试证据（`prove` 的 `build` 义务输入）。
/// 字段顺序：checked（是否声明端口包并执行了构建/测试）、ok（构建与测试是否通过）、
/// target（构建 target）、detail（失败详情，空串表示无）。
pub struct BuildEvidence(Bool, Bool, String, String)

///|
pub fn BuildEvidence::new(
  checked : Bool,
  ok : Bool,
  target : String,
  detail : String,
) -> BuildEvidence {
  BuildEvidence(checked, ok, target, detail)
}

///|
pub fn BuildEvidence::checked(self : BuildEvidence) -> Bool {
  self.0
}

///|
pub fn BuildEvidence::ok(self : BuildEvidence) -> Bool {
  self.1
}

///|
pub fn BuildEvidence::target(self : BuildEvidence) -> String {
  self.2
}

///|
pub fn BuildEvidence::detail(self : BuildEvidence) -> String {
  self.3
}

///|
/// 义务清单报告：字段顺序 json, proven, unproven, excluded, lines, unproven_lines。
pub struct ObligationsReport(
  Json,
  Int32,
  Int32,
  Int32,
  Array[String],
  Array[String],
)

///|
pub fn ObligationsReport::json(self : ObligationsReport) -> Json {
  self.0
}

///|
pub fn ObligationsReport::proven(self : ObligationsReport) -> Int32 {
  self.1
}

///|
pub fn ObligationsReport::unproven(self : ObligationsReport) -> Int32 {
  self.2
}

///|
pub fn ObligationsReport::excluded(self : ObligationsReport) -> Int32 {
  self.3
}

///|
/// 人读逐条行（`  <status> <id> (<surface>): <evidence>`）。
pub fn ObligationsReport::lines(self : ObligationsReport) -> Array[String] {
  self.4
}

///|
/// 未证明义务清单（`id：evidence`），供 `prove` 的 `not_proven[]` 直接引用。
pub fn ObligationsReport::unproven_lines(
  self : ObligationsReport,
) -> Array[String] {
  self.5
}

///|
/// 由已有证据推导义务清单：
/// - `observed`：观测文件是否存在（无观测不得声称覆盖）；
/// - `error-branches`：带 `error` 的录制动作（无 → `excluded`，全盖 → `proven`）；
/// - `dimension:<argv|stdin|env>`：非空喂过该维度的动作数（无动作 → `excluded`）；
/// - `surface:<files|http|exit|stdout|stderr>`：录制是否校验了该观测面；
/// - `new-input`（surface `fuzz`）：fuzz 是否运行且无不一致；
/// - `contract`：`contract.json` 是否已签名且校验通过。
pub fn build_obligations_report(
  unit~ : String,
  target~ : String,
  coverage~ : Coverage,
  error_covered~ : Int32,
  evidence~ : Array[(String, String)],
  observed~ : Bool,
  fuzz~ : FuzzSummary,
  contract_signed~ : Bool,
  build? : BuildEvidence,
  session_entries? : Array[(String, Int32)],
) -> ObligationsReport {
  let entries : Array[(String, String, String, String)] = []
  if observed {
    entries.push(("observed", "evidence", "proven", "observed.jsonl 存在"))
  } else {
    entries.push(
      (
        "observed", "evidence", "unproven", "缺少 observed.jsonl：尚无观测证据",
      ),
    )
  }
  // W223 / CS-212：会话 unit（存在 session.json）附加 session:entries 义务
  match session_entries {
    Some(counts) =>
      if counts.length() > 0 {
        let missing : Array[String] = []
        let parts : Array[String] = []
        for pair in counts {
          parts.push(pair.0 + "=" + pair.1.to_string())
          if pair.1 == 0 {
            missing.push(pair.0)
          }
        }
        if missing.length() == 0 {
          entries.push(
            (
              "session:entries",
              "session",
              "proven",
              "entries=" +
              counts.length().to_string() +
              " 全部有动作（" +
              parts.join(",") +
              "）",
            ),
          )
        } else {
          entries.push(
            (
              "session:entries",
              "session",
              "unproven",
              "存在无动作入口：" + missing.join(","),
            ),
          )
        }
      }
    None => ()
  }
  let total = coverage.error_total()
  let covered = if error_covered > total {
    total
  } else if error_covered < 0 {
    0
  } else {
    error_covered
  }
  if total == 0 {
    entries.push(
      ("error-branches", "error-branch", "excluded", "录制无 error 分支"),
    )
  } else {
    let detail = "covered=" + covered.to_string() + "/" + total.to_string()
    if covered == total {
      let ref_text = match first_error_case(evidence) {
        Some(id) => " case=" + id
        None => ""
      }
      entries.push(
        ("error-branches", "error-branch", "proven", detail + ref_text),
      )
    } else {
      entries.push(("error-branches", "error-branch", "unproven", detail))
    }
  }
  let actions = coverage.actions()
  let dims : Array[(String, Int32)] = [
    ("argv", coverage.argv_covered()),
    ("stdin", coverage.stdin_covered()),
    ("env", coverage.env_covered()),
  ]
  for dim in dims {
    let id = "dimension:" + dim.0
    if actions == 0 {
      entries.push((id, "dimension", "excluded", "录制无动作"))
    } else if dim.1 > 0 {
      let ref_text = match evidence_case_for(evidence, id) {
        Some(case_id) => " case=" + case_id
        None => ""
      }
      entries.push(
        (
          id,
          "dimension",
          "proven",
          "covered=" + dim.1.to_string() + "/" + actions.to_string() + ref_text,
        ),
      )
    } else {
      entries.push(
        (id, "dimension", "unproven", "covered=0/" + actions.to_string()),
      )
    }
  }
  let surfaces : Array[(String, Bool)] = [
    ("files", coverage.checks_files()),
    ("http", coverage.checks_http()),
    ("exit", coverage.checks_exit()),
    ("stdout", coverage.checks_stdout()),
    ("stderr", coverage.checks_stderr()),
  ]
  for surface in surfaces {
    let id = "surface:" + surface.0
    if surface.1 {
      let ref_text = match evidence_case_for(evidence, id) {
        Some(case_id) => " case=" + case_id
        None => ""
      }
      entries.push(
        (id, "surface", "proven", "录制校验该观测面" + ref_text),
      )
    } else {
      entries.push((id, "surface", "unproven", "录制未校验该观测面"))
    }
  }
  if !fuzz.ran() {
    entries.push(("new-input", "fuzz", "unproven", "fuzz 未运行"))
  } else if fuzz.mismatches() > 0 {
    entries.push(
      (
        "new-input",
        "fuzz",
        "unproven",
        "cases=" +
        fuzz.cases().to_string() +
        " mismatches=" +
        fuzz.mismatches().to_string(),
      ),
    )
  } else {
    entries.push(
      (
        "new-input",
        "fuzz",
        "proven",
        "cases=" + fuzz.cases().to_string() + " mismatches=0",
      ),
    )
  }
  if contract_signed {
    entries.push(
      ("contract", "contract", "proven", "contract.json 校验通过"),
    )
  } else {
    entries.push(
      ("contract", "contract", "unproven", "未签名或缺少 contract.json"),
    )
  }
  match build {
    Some(be) =>
      if be.checked() && be.ok() {
        entries.push(
          (
            "build",
            "build",
            "proven",
            "moon build/test 通过（target=" + be.target() + "）",
          ),
        )
      } else if be.checked() {
        let detail = if be.detail() == "" {
          "构建/测试失败"
        } else {
          be.detail()
        }
        entries.push(("build", "build", "unproven", detail))
      } else {
        entries.push(
          (
            "build", "build", "unproven", "端口构建/测试：未执行（未声明端口包；--port 或 manifest.port 可提供）",
          ),
        )
      }
    None => ()
  }
  let mut proven = 0
  let mut unproven = 0
  let mut excluded = 0
  let items : Array[Json] = []
  let lines : Array[String] = []
  let unproven_lines : Array[String] = []
  for entry in entries {
    if entry.2 == "proven" {
      proven += 1
    } else if entry.2 == "unproven" {
      unproven += 1
      unproven_lines.push(entry.0 + "：" + entry.3)
    } else {
      excluded += 1
    }
    items.push(obligation_item(entry.0, entry.1, entry.2, entry.3))
    lines.push(
      "  " + entry.2 + " " + entry.0 + " (" + entry.1 + "): " + entry.3,
    )
  }
  let summary : Map[String, Json] = Map([])
  summary["proven"] = Json::number(proven.to_double())
  summary["unproven"] = Json::number(unproven.to_double())
  summary["excluded"] = Json::number(excluded.to_double())
  let root : Map[String, Json] = Map([])
  root["schema"] = Json::string("moonbit-anything/obligations@1")
  root["unit"] = Json::string(unit)
  root["target"] = Json::string(target)
  root["observed"] = Json::boolean(observed)
  root["summary"] = Json::object(summary)
  root["obligations"] = Json::array(items)
  ObligationsReport(
    Json::object(root),
    proven,
    unproven,
    excluded,
    lines,
    unproven_lines,
  )
}

///|
/// 人读摘要行。
pub fn obligations_summary_line(
  unit~ : String,
  target~ : String,
  proven~ : Int32,
  unproven~ : Int32,
  excluded~ : Int32,
) -> String {
  "obligations: unit=" +
  unit +
  " target=" +
  target +
  " proven=" +
  proven.to_string() +
  " unproven=" +
  unproven.to_string() +
  " excluded=" +
  excluded.to_string()
}
