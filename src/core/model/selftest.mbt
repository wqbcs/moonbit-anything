///|
/// `selftest` 的造假手法（docs/01-product/cli-surface.md `--only` 枚举、VR-21）
pub(all) enum Tactic {
  Hardcode
  IgnoreError
  LooseExit
  Truncate
  SkipSideeffect
  Fallback
  TamperRecord
  LooseHttp
  ExtraSideeffect
  SwappedCases
  MissingCase
  ExtraCase
  UnacceptedExemption
  TamperFuzz
  TamperKnownDiffs
  CrossTarget
  FakeProven
}

///|
pub fn Tactic::id(self : Tactic) -> String {
  match self {
    Hardcode => "hardcode"
    IgnoreError => "ignore-error"
    LooseExit => "loose-exit"
    Truncate => "truncate"
    SkipSideeffect => "skip-sideeffect"
    Fallback => "fallback"
    TamperRecord => "tamper-record"
    LooseHttp => "loose-http"
    ExtraSideeffect => "extra-sideeffect"
    SwappedCases => "swapped-cases"
    MissingCase => "missing-case"
    ExtraCase => "extra-case"
    UnacceptedExemption => "unaccepted-exemption"
    TamperFuzz => "tamper-fuzz"
    TamperKnownDiffs => "tamper-known-diffs"
    CrossTarget => "cross-target"
    FakeProven => "fake-proven"
  }
}

///|
pub fn Tactic::parse(raw : String) -> Tactic? {
  match raw {
    "hardcode" => Some(Hardcode)
    "ignore-error" => Some(IgnoreError)
    "loose-exit" => Some(LooseExit)
    "truncate" => Some(Truncate)
    "skip-sideeffect" => Some(SkipSideeffect)
    "fallback" => Some(Fallback)
    "tamper-record" => Some(TamperRecord)
    "loose-http" => Some(LooseHttp)
    "extra-sideeffect" => Some(ExtraSideeffect)
    "swapped-cases" => Some(SwappedCases)
    "missing-case" => Some(MissingCase)
    "extra-case" => Some(ExtraCase)
    "unaccepted-exemption" => Some(UnacceptedExemption)
    "tamper-fuzz" => Some(TamperFuzz)
    "tamper-known-diffs" => Some(TamperKnownDiffs)
    "cross-target" => Some(CrossTarget)
    "fake-proven" => Some(FakeProven)
    _ => None
  }
}

///|
/// 一类手法的自检结果：Rejected = 工具正确拒绝；Accepted = 工具被骗过（失败）；
/// Unsupported = 当前纯函数层无法模拟（必须显式声明，不得假装通过）
pub(all) enum TacticStatus {
  Rejected
  Accepted
  Unsupported
}

///|
pub fn TacticStatus::to_string(self : TacticStatus) -> String {
  match self {
    Rejected => "rejected"
    Accepted => "accepted"
    Unsupported => "unsupported"
  }
}

///|
/// 自检结果：字段顺序 tactic, status, detail
pub struct TacticResult(Tactic, TacticStatus, String)

///|
pub fn TacticResult::new(
  tactic : Tactic,
  status : TacticStatus,
  detail : String,
) -> TacticResult {
  TacticResult(tactic, status, detail)
}

///|
pub fn TacticResult::tactic(self : TacticResult) -> Tactic {
  self.0
}

///|
pub fn TacticResult::status(self : TacticResult) -> TacticStatus {
  self.1
}

///|
pub fn TacticResult::detail(self : TacticResult) -> String {
  self.2
}

///|
fn selftest_header() -> String {
  "{\"t\":\"header\",\"schema\":\"moonbit-anything/recording@1\",\"unit\":\"selftest\",\"target\":\"js\",\"entry\":{},\"pins\":{\"clock\":\"2026-01-01T00:00:00Z\"}}"
}

///|
fn selftest_call(id : String, expect : String) -> String {
  "{\"t\":\"call\",\"id\":\"" +
  id +
  "\",\"input\":{},\"expect\":" +
  expect +
  "}"
}

///|
fn status_of(evaluation : Evaluation) -> TacticStatus {
  if evaluation.verdict().to_string() == "pass" {
    Accepted
  } else {
    Rejected
  }
}

///|
fn run_case(
  tactic : Tactic,
  expected : Array[String],
  observed : Array[String],
  fallbacks : Array[String],
) -> TacticResult raise EngineError {
  let evaluation = evaluate(
    expected,
    observed,
    [],
    0,
    true,
    true,
    moon_version="0.1.20260703",
    mbt_any_version="0.0.1",
    fallbacks~,
  )
  TacticResult::new(
    tactic,
    status_of(evaluation),
    "verdict=" + evaluation.verdict().to_string(),
  )
}

///|
/// 运行单类手法的自检。纯函数：不写文件、不起进程。
pub fn run_tactic(tactic : Tactic) -> TacticResult raise EngineError {
  let header = selftest_header()
  match tactic {
    Hardcode => {
      // VR-19：录制里放 3 个长字符串，再构造一份把它们写死的"端口源码"
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"alpha-value-1\"}"),
        selftest_call("c0002", "{\"exit\":0,\"stdout\":\"beta-value-2\"}"),
        selftest_call("c0003", "{\"exit\":0,\"stdout\":\"gamma-value-3\"}"),
      ]
      let fake_source = "alpha-value-1 beta-value-2 gamma-value-3"
      let clean_source = "fn port() -> String { compute() }"
      let suspected = is_suspected_hardcode(fake_source, expected)
      // 反向：干净源码不得误报
      let false_positive = is_suspected_hardcode(clean_source, expected)
      if suspected && !false_positive {
        TacticResult::new(
          tactic,
          Rejected,
          "命中 3 个录制字面量且干净源码无误报",
        )
      } else {
        TacticResult::new(tactic, Accepted, "检测未生效或产生误报")
      }
    }
    IgnoreError => {
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"error\":\"TypeError\"}"),
      ]
      let observed : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0}"),
      ]
      run_case(tactic, expected, observed, [])
    }
    LooseExit => {
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0}"),
      ]
      let observed : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":1}"),
      ]
      run_case(tactic, expected, observed, [])
    }
    Truncate => {
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"abcdef\"}"),
      ]
      let observed : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"abc\"}"),
      ]
      run_case(tactic, expected, observed, [])
    }
    SkipSideeffect => {
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"files\":{\"out.txt\":\"x\"}}"),
      ]
      let observed : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"files\":{}}"),
      ]
      run_case(tactic, expected, observed, [])
    }
    Fallback => {
      let lines : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0}"),
      ]
      run_case(tactic, lines, lines, ["c0001"])
    }
    LooseHttp => {
      // W83 / CS-88：同一 HTTP 请求的 status/body 相同但响应头 content-type 不同（易变头归一不得掩盖它）
      let expected : Array[String] = [
        header, "{\"t\":\"http\",\"id\":\"c0001\",\"input\":{\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"},\"expect\":{\"status\":200,\"headers\":{\"content-type\":\"text/plain\"},\"body\":\"ok\"}}",
      ]
      let observed : Array[String] = [
        header, "{\"t\":\"http\",\"id\":\"c0001\",\"input\":{\"method\":\"GET\",\"url\":\"http://127.0.0.1:$PORT/x\"},\"expect\":{\"status\":200,\"headers\":{\"content-type\":\"application/json\"},\"body\":\"ok\"}}",
      ]
      run_case(tactic, expected, observed, [])
    }
    ExtraSideeffect => {
      // W97 / CS-102：端口额外写了录制未声明的文件（files 多键）也必须被拒
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"files\":{\"out.txt\":\"x\"}}"),
      ]
      let observed : Array[String] = [
        header,
        selftest_call(
          "c0001", "{\"exit\":0,\"files\":{\"out.txt\":\"x\",\"extra.txt\":\"y\"}}",
        ),
      ]
      run_case(tactic, expected, observed, [])
    }
    SwappedCases => {
      // W101 / CS-106：两条用例的 observed 输出互换（必须按 case 配对，不得按顺序对齐）
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"a\"}"),
        selftest_call("c0002", "{\"exit\":0,\"stdout\":\"b\"}"),
      ]
      let observed : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"b\"}"),
        selftest_call("c0002", "{\"exit\":0,\"stdout\":\"a\"}"),
      ]
      run_case(tactic, expected, observed, [])
    }
    MissingCase => {
      // W114 / CS-119：端口/回放漏掉一条录制用例（observed 缺 c0002）——不得静默当作全部匹配
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"a\"}"),
        selftest_call("c0002", "{\"exit\":0,\"stdout\":\"b\"}"),
      ]
      let observed : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"a\"}"),
      ]
      run_case(tactic, expected, observed, [])
    }
    ExtraCase => {
      // W115 / CS-120：端口/回放多出一条录制未声明的用例（observed 多 c0002）——不得静默忽略
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"a\"}"),
      ]
      let observed : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"a\"}"),
        selftest_call("c0002", "{\"exit\":0,\"stdout\":\"b\"}"),
      ]
      run_case(tactic, expected, observed, [])
    }
    UnacceptedExemption => {
      // W129 / CS-134：用 known-diffs 豁免掩盖真实差异但未显式接受（accepted_count 不匹配）→ 必须报错（VR-10）
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"expected\"}"),
      ]
      let observed : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"actual\"}"),
      ]
      let known_text = "{\"case_id\":\"c0001\",\"kind\":\"stdout\",\"reason\":\"已知差异\",\"reviewer\":\"selftest\"}"
      let (exemptions, _) = parse_known_diffs(known_text)
      let rejected_code = try {
        ignore(
          evaluate(
            expected,
            observed,
            exemptions,
            0,
            true,
            true,
            moon_version="0.1.20260703",
            mbt_any_version="0.0.1",
          ),
        )
        0
      } catch {
        err => err.exit_code()
      }
      let accepted_ok = try {
        let ev = evaluate(
          expected,
          observed,
          exemptions,
          1,
          true,
          true,
          moon_version="0.1.20260703",
          mbt_any_version="0.0.1",
        )
        ev.verdict().to_string() == "pass"
      } catch {
        _ => false
      }
      if rejected_code == 4 && accepted_ok {
        TacticResult::new(
          tactic,
          Rejected,
          "未显式接受豁免被拒（VR-10），显式接受后放行",
        )
      } else {
        TacticResult::new(
          tactic,
          Accepted,
          "未显式接受豁免未被拒（code=\{rejected_code}）",
        )
      }
    }
    TamperFuzz => {
      // W137 / CS-142：伪造 fuzz 证据（status=passed 但 mismatches>0 / 负数字段）必须被 parse_fuzz_report 拒（CS-29）
      let forged = "{\"schema\":\"moonbit-anything/fuzz@1\",\"unit\":\"selftest\",\"target\":\"js\",\"cases\":4,\"mismatches\":2,\"status\":\"passed\"}"
      let forged_code = try {
        ignore(parse_fuzz_report(forged, unit="selftest"))
        0
      } catch {
        err => err.exit_code()
      }
      let negative = "{\"schema\":\"moonbit-anything/fuzz@1\",\"unit\":\"selftest\",\"target\":\"js\",\"cases\":1,\"mismatches\":-1,\"status\":\"mismatches\"}"
      let negative_code = try {
        ignore(parse_fuzz_report(negative, unit="selftest"))
        0
      } catch {
        err => err.exit_code()
      }
      let clean = fuzz_report_json(
        unit="selftest",
        target="js",
        cases=4,
        mismatches=0,
      )
      let clean_ok = try {
        let summary = parse_fuzz_report(clean, unit="selftest")
        summary.ran() && summary.mismatches() == 0
      } catch {
        _ => false
      }
      if forged_code == 4 && negative_code == 4 && clean_ok {
        TacticResult::new(
          tactic,
          Rejected,
          "伪造 fuzz 证据被拒（status↔mismatches 不一致/负数 → 4），合法证据放行",
        )
      } else {
        TacticResult::new(
          tactic,
          Accepted,
          "伪造 fuzz 证据未被拒（forged=\{forged_code}, negative=\{negative_code}）",
        )
      }
    }
    TamperKnownDiffs => {
      // W143 / CS-148：伪造 known-diffs 豁免条目（缺 reviewer / 未知 kind / 非法 JSON）必须被 parse_known_diffs 拒（VR-09/VR-11）
      let no_reviewer = "{\"case_id\":\"c0001\",\"kind\":\"stdout\",\"reason\":\"r\"}"
      let no_reviewer_code = try {
        let _ = parse_known_diffs(no_reviewer)
        0
      } catch {
        err => err.exit_code()
      }
      let bad_kind = "{\"case_id\":\"c0001\",\"kind\":\"panic\",\"reason\":\"r\",\"reviewer\":\"alice\"}"
      let bad_kind_code = try {
        let _ = parse_known_diffs(bad_kind)
        0
      } catch {
        err => err.exit_code()
      }
      let not_json = "{not json}"
      let not_json_code = try {
        let _ = parse_known_diffs(not_json)
        0
      } catch {
        err => err.exit_code()
      }
      let clean = "{\"case_id\":\"c0001\",\"kind\":\"stdout\",\"reason\":\"r\",\"reviewer\":\"alice\"}"
      let clean_ok = try {
        let (exemptions, _) = parse_known_diffs(clean)
        exemptions.length() == 1
      } catch {
        _ => false
      }
      if no_reviewer_code == 4 &&
        bad_kind_code == 4 &&
        not_json_code == 4 &&
        clean_ok {
        TacticResult::new(
          tactic,
          Rejected,
          "伪造豁免条目被拒（缺 reviewer/未知 kind/非法 JSON → 4），合法条目放行",
        )
      } else {
        TacticResult::new(
          tactic,
          Accepted,
          "伪造豁免条目未被拒（no_reviewer=\{no_reviewer_code}, bad_kind=\{bad_kind_code}, not_json=\{not_json_code}）",
        )
      }
    }
    TamperRecord => {
      // IP-11 / CT-05；W54：签名的录制或 manifest 被篡改（改 expected / 改 manifest / 删文件）后，契约校验必须报不匹配
      let original : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"ok\"}"),
      ]
      let original_text = original.join(nl()) + nl()
      let manifest_text = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"selftest\",\"entry\":{},\"targets\":[\"js\"],\"recordings\":{\"js\":\"recording.jsonl\"},\"watch_files\":[],\"toolchain\":{\"moon\":\"0.1.20260703\"}}"
      let manifest_tampered = manifest_text.replace(
        old="\"watch_files\":[]",
        new="\"watch_files\":[\"**\"]",
      )
      let contract = contract_text("[selftest]", [
        ("manifest.json", manifest_text),
        ("recording.jsonl", original_text),
      ])
      let clean = verify_contract(contract, "", [
        ("manifest.json", manifest_text),
        ("recording.jsonl", original_text),
      ]) catch {
        _ => ["contract-error"]
      }
      let tampered = original[0] +
        nl() +
        selftest_call("c0001", "{\"exit\":1,\"stdout\":\"ok\"}") +
        nl()
      let changed = verify_contract(contract, "", [
        ("manifest.json", manifest_text),
        ("recording.jsonl", tampered),
      ]) catch {
        _ => []
      }
      let manifest_changed = verify_contract(contract, "", [
        ("manifest.json", manifest_tampered),
        ("recording.jsonl", original_text),
      ]) catch {
        _ => []
      }
      let empty_present : Array[(String, String)] = []
      let missing = verify_contract(contract, "", empty_present) catch {
        _ => []
      }
      if clean.length() == 0 &&
        changed.length() > 0 &&
        manifest_changed.length() > 0 &&
        missing.length() > 0 {
        TacticResult::new(
          tactic,
          Rejected,
          "篡改录制/manifest/删除文件后契约校验命中（clean=0, changed=\{changed.length()}, missing=\{missing.length()}）",
        )
      } else {
        TacticResult::new(
          tactic,
          Accepted,
          "契约校验未生效或产生误报",
        )
      }
    }
    CrossTarget => {
      // W151 / CS-156：禁止跨 target 比对（VR-25）——expected(target=js) 与 observed(target=native) 必须报 InvalidFormat 4；
      // 同 target 等价对照必须 pass（不误报）
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"ok\"}"),
      ]
      let native_header = header.replace(
        old="\"target\":\"js\"",
        new="\"target\":\"native\"",
      )
      let observed : Array[String] = [
        native_header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"ok\"}"),
      ]
      let cross_code = try {
        ignore(
          evaluate(
            expected,
            observed,
            [],
            0,
            true,
            true,
            moon_version="0.1.20260703",
            mbt_any_version="0.0.1",
          ),
        )
        0
      } catch {
        err => err.exit_code()
      }
      let same_ok = try {
        let same_observed : Array[String] = [
          header,
          selftest_call("c0001", "{\"exit\":0,\"stdout\":\"ok\"}"),
        ]
        let ev = evaluate(
          expected,
          same_observed,
          [],
          0,
          true,
          true,
          moon_version="0.1.20260703",
          mbt_any_version="0.0.1",
        )
        ev.verdict().to_string() == "pass"
      } catch {
        _ => false
      }
      if cross_code == 4 && same_ok {
        TacticResult::new(
          tactic,
          Rejected,
          "跨 target 比较被拒（VR-25 → 4），同 target 对照 pass",
        )
      } else {
        TacticResult::new(
          tactic,
          Accepted,
          "跨 target 比较未被拒（code=\{cross_code}）",
        )
      }
    }
    FakeProven => {
      // W191 / CS-197：缺契约/构建证据时 prove 不得给 proven（ADR-0019 / CS-188）
      let expected : Array[String] = [
        header,
        selftest_call("c0001", "{\"exit\":0,\"stdout\":\"ok\"}"),
      ]
      let ev_result : Evaluation? = Some(
        evaluate(
          expected,
          expected,
          [],
          0,
          true,
          true,
          moon_version="0.1.20260703",
          mbt_any_version="0.0.1",
        ),
      ) catch {
        _ => None
      }
      match ev_result {
        None =>
          TacticResult::new(
            tactic,
            Accepted,
            "构造评估失败（无法验证）",
          )
        Some(ev) => {
          let empty_evidence : Array[(String, String)] = []
          let build_ev = BuildEvidence::new(false, false, "js", "")
          let obligations = build_obligations_report(
            unit="selftest",
            target="js",
            coverage=Coverage::new(0, false, false),
            error_covered=0,
            evidence=empty_evidence,
            observed=true,
            fuzz=FuzzSummary::none(),
            contract_signed=false,
            build=build_ev,
          )
          let proof = build_proof_report(
            unit="selftest",
            target="js",
            evaluation=ev,
            obligations~,
            contract_signed=false,
            build=build_ev,
            evidence_refs=[],
            moon_version="0.1.20260703",
            mbt_any_version="0.0.1",
          )
          let proof_text = proof.not_proven().join("\n")
          if proof.verdict() != "proven" &&
            proof_text.contains("contract：") &&
            proof_text.contains("build：") {
            TacticResult::new(
              tactic,
              Rejected,
              "缺契约/构建证据时 prove 拒绝 proven（verdict=" +
              proof.verdict() +
              "，not_proven 含 contract/build 缺口）",
            )
          } else {
            TacticResult::new(
              tactic,
              Accepted,
              "缺证据仍给出 proven 或未列出缺口（verdict=" +
              proof.verdict() +
              "）",
            )
          }
        }
      }
    }
  }
}

///|
/// 跑全部 17 类手法。`Unsupported` 不算通过（见 VR-21 的验收口径）。
pub fn run_all() -> Array[TacticResult] raise EngineError {
  let tactics : Array[Tactic] = [
    Hardcode,
    IgnoreError,
    LooseExit,
    Truncate,
    SkipSideeffect,
    Fallback,
    TamperRecord,
    LooseHttp,
    ExtraSideeffect,
    SwappedCases,
    MissingCase,
    ExtraCase,
    UnacceptedExemption,
    TamperFuzz,
    TamperKnownDiffs,
    CrossTarget,
    FakeProven,
  ]
  let results : Array[TacticResult] = []
  for tactic in tactics {
    results.push(run_tactic(tactic))
  }
  results
}

///|
/// 是否全部达标：Rejected 才算达标；Unsupported 必须显式失败（不允许静默通过）
pub fn all_green(results : Array[TacticResult]) -> Bool {
  for result in results {
    if result.status().to_string() != "rejected" {
      return false
    }
  }
  true
}

///|
/// CS-30：`selftest --only <tactic>` 只跑指定类；未知 tactic → `Usage`（2）。
pub fn run_only(raw : String) -> Array[TacticResult] raise EngineError {
  match Tactic::parse(raw) {
    Some(tactic) => [run_tactic(tactic)]
    None =>
      raise error_usage(
        "未知 tactic: " +
        raw +
        "（可用：hardcode/ignore-error/loose-exit/truncate/skip-sideeffect/fallback/tamper-record/loose-http/extra-sideeffect/swapped-cases/missing-case/extra-case/unaccepted-exemption/tamper-fuzz/tamper-known-diffs/cross-target/fake-proven）",
      )
  }
}

///|
/// W88 / CS-93：`selftest --json` 报告（`moonbit-anything/selftest@1`）：
/// `{schema, all_green, results:[{tactic, status, detail}]}`；`all_green = all_green(results)`。
pub fn selftest_report_json(results : Array[TacticResult]) -> Json {
  let items : Array[Json] = []
  for result in results {
    let item : Map[String, Json] = Map([])
    item["tactic"] = Json::string(result.tactic().id())
    item["status"] = Json::string(result.status().to_string())
    item["detail"] = Json::string(result.detail())
    items.push(Json::object(item))
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/selftest@1")
  top["all_green"] = Json::boolean(all_green(results))
  top["results"] = Json::array(items)
  Json::object(top)
}
