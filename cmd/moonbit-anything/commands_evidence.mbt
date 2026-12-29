///|
/// W165 / CS-170：cmd 层证据/分析类子命令实现（coverage / confidence / next / drift）。
/// 从 `main.mbt` 迁出，签名统一为 `(parsed, path_roots)`；新增命令时 main 只保留分发一行
/// （约定见 extending.md §1）。

///|
/// `coverage <unit>`：录制覆盖与证据报告（CS-04 / CS-85）。
fn cmd_coverage(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let ctx = unit_context(parsed)
  let ctx = ctx.with_target(parsed, "coverage")
  let unit = ctx.unit
  let dir = ctx.dir
  let fs = ctx.fs
  let target_opt = ctx.target
  let (analysis, rec_unit, rec_target, observed_present) = analyze_unit_coverage(
    fs,
    dir,
    unit,
    path_roots,
    target?=target_opt,
    strict=parsed.has_flag("strict"),
  ) catch {
    err => die_engine(err)
  }
  note_error_target(rec_target)
  let fuzz_scoped = @model.load_fuzz_summary(fs, dir, unit, target=rec_target) catch {
    err => die_engine(err)
  }
  if parsed.has_flag("json") {
    let json = @model.coverage_json(
      unit=rec_unit,
      target=rec_target,
      coverage=analysis.coverage(),
      error_covered=analysis.error_covered(),
      evidence=analysis.evidence(),
      observed=observed_present,
      fuzz=fuzz_scoped,
    )
    println(json.stringify(indent=2))
  } else {
    print_coverage_human(
      rec_unit, rec_target, observed_present, analysis, fuzz_scoped,
    )
  }
  exit_with(0)
}

///|
/// `confidence <unit>`：覆盖/证据 + evaluation 裁决 + `--diagnose` 诊断包（IP-14 / CS-165）。
async fn cmd_confidence(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let ctx = unit_context(parsed)
  let unit = ctx.unit
  let dir = ctx.dir
  if parsed.has_flag("diagnose") {
    diagnose_begin(unit, dir)
  }
  let accepted = @model.resolve_accepted_count(
    parsed.flag("accept-known-diffs"),
  ) catch {
    err => die_engine(err)
  }
  let ctx = ctx.with_target(parsed, "confidence")
  let fs = ctx.fs
  let target_opt = ctx.target
  let fuzz_target = match target_opt {
    Some(t) => t
    None => recording_header_target(fs, dir) catch { err => die_engine(err) }
  }
  note_error_target(fuzz_target)
  let fuzz_scoped = @model.load_fuzz_summary(fs, dir, unit, target=fuzz_target) catch {
    err => die_engine(err)
  }
  let float_tolerance = @model.resolve_float_tolerance(
    parsed.flag("float-tolerance"),
  ) catch {
    err => die_engine(err)
  }
  let moon_version = resolve_moon_version_now()
  let conf_manifest = load_manifest_checked(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let port_source = resolve_port_source(
    @model.resolve_port_dir(None, conf_manifest.port()),
    None,
    fs,
  )
  let evaluation = @model.run_unit(
    fs,
    dir,
    unit,
    true,
    true,
    moon_version~,
    mbt_any_version=@model.mbt_any_version(),
    accepted_count=accepted,
    allow_fallback=parsed.has_flag("allow-fallback"),
    target?=target_opt,
    tolerance=float_tolerance,
    roots=path_roots,
    strict=parsed.has_flag("strict"),
    port_source?,
    fuzz=fuzz_scoped,
  ) catch {
    err => die_engine(err)
  }
  // 诚实披露：confidence 不执行构建/测试，不得让 verdict=pass 被误读为含构建证据
  append_evaluation_note(
    evaluation, "端口构建/测试：未执行（confidence 不做构建/测试；需要构建证据请用 gate）",
  )
  // IP-14：confidence = 真实覆盖/证据 + evaluation 的 verdict/not_proven（CS-07…CS-09）
  let (conf_rec_path, _) = resolve_unit_paths(fs, dir, unit, target_opt)
  let conf_recording = fs.read(conf_rec_path) catch { err => die_engine(err) }
  let rec_lines = @model.split_text_lines(conf_recording)
  let rec_header = if rec_lines.length() == 0 {
    die_engine(@model.error_invalid_format("recording", "录制不能为空"))
  } else {
    @model.parse_header(rec_lines[0]) catch {
      err => die_engine_recording(err, conf_rec_path)
    }
  }
  let analysis = @model.analyze_coverage(
    rec_lines,
    false,
    @model.error_diff_case_ids(evaluation.cases()),
    observed=true,
  ) catch {
    err => die_engine(err)
  }
  // W177 / CS-182：confidence --trace（ER-11）：逐 action 轨迹行写 stderr（无逐动作计时，ms=na）
  if parsed.has_flag("trace") {
    let no_timings : Array[Int64] = []
    let observed_text = diagnose_observed_text(fs, dir, unit, target_opt)
    let trace_rows = @model.trace_lines(
      conf_recording,
      observed_text,
      evaluation.cases(),
      no_timings,
    )
    for row in trace_rows {
      eprint_line("moonbit-anything: trace " + row)
    }
  }
  if parsed.has_flag("json") {
    let base = @model.coverage_json(
      unit=rec_header.unit(),
      target=rec_header.target(),
      coverage=analysis.coverage(),
      error_covered=analysis.error_covered(),
      evidence=analysis.evidence(),
      observed=true,
      fuzz=fuzz_scoped,
    )
    let out_json = match base {
      Object(map) => {
        map["verdict"] = Json::string(evaluation.verdict().to_string())
        let np : Array[Json] = []
        for line in evaluation.not_proven() {
          np.push(Json::string(line))
        }
        map["not_proven"] = Json::array(np)
        Json::object(map)
      }
      other => other
    }
    let out_json = @model.mark_experimental(
      out_json,
      experimental_for_report_target(rec_header.target()),
    )
    println(out_json.stringify(indent=2))
  } else {
    for line in evaluation.not_proven() {
      println(line)
    }
    println("verdict=" + evaluation.verdict().to_string())
    if experimental_for_report_target(rec_header.target()) {
      println(experimental_human_line())
    }
    print_coverage_human(
      rec_header.unit(),
      rec_header.target(),
      true,
      analysis,
      fuzz_scoped,
    )
  }
  // W160 / CS-165：confidence --diagnose 成功写诊断包（counts 来自 evaluation）
  if parsed.has_flag("diagnose") {
    let diag_manifest_json : Json? = Some(
      @model.manifest_summary_of(conf_manifest),
    )
    let recent = @model.diagnostics_recent_cases(
      diagnose_observed_text(fs, dir, unit, target_opt),
      evaluation.cases(),
    )
    write_diagnostics_success(
      unit=rec_header.unit(),
      target=rec_header.target(),
      dir~,
      manifest_summary=diag_manifest_json,
      counts=evaluation.counts(),
      recent_cases=recent,
    )
  }
  exit_with(exit_code_for(evaluation.verdict()))
}

///|
/// `next <unit>`：下一步建议 + `--diagnose` 诊断包（IP-12 / CS-165）。
async fn cmd_next(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let ctx = unit_context(parsed)
  let unit = ctx.unit
  let dir = ctx.dir
  if parsed.has_flag("diagnose") {
    diagnose_begin(unit, dir)
  }
  let ctx = ctx.with_target(parsed, "next")
  let fs = ctx.fs
  let target_opt = ctx.target
  let manifest = load_manifest_checked(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let port_declared = @model.resolve_port_dir(
      parsed.flag("port"),
      manifest.port(),
    )
    is Some(_)
  let target = match target_opt {
    Some(t) => t
    None => recording_header_target(fs, dir) catch { err => die_engine(err) }
  }
  note_error_target(target)
  let fuzz_scoped = @model.load_fuzz_summary(fs, dir, unit, target~) catch {
    err => die_engine(err)
  }
  let float_tolerance = @model.resolve_float_tolerance(
    parsed.flag("float-tolerance"),
  ) catch {
    err => die_engine(err)
  }
  let moon_version = resolve_moon_version_now()
  let kd_path = dir + "/" + @model.known_diffs_file()
  let next_accepted : Int32 = if fs.exists(kd_path) {
    let kd_text = fs.read(kd_path) catch { err => die_engine(err) }
    let (exemptions, _) = @model.parse_known_diffs(kd_text) catch {
      err => die_engine(err)
    }
    exemptions.length()
  } else {
    0
  }
  let port_source = resolve_port_source(
    @model.resolve_port_dir(parsed.flag("port"), manifest.port()),
    None,
    fs,
  )
  let evaluation = @model.run_unit(
    fs,
    dir,
    unit,
    true,
    true,
    moon_version~,
    mbt_any_version=@model.mbt_any_version(),
    accepted_count=next_accepted,
    allow_fallback=false,
    target?=target_opt,
    tolerance=float_tolerance,
    roots=path_roots,
    strict=parsed.has_flag("strict"),
    port_source?,
    fuzz=fuzz_scoped,
  ) catch {
    err => die_engine(err)
  }
  let verdict_text = evaluation.verdict().to_string()
  let (next_rec_path, _) = resolve_unit_paths(fs, dir, unit, target_opt)
  let recording_text = fs.read(next_rec_path) catch { err => die_engine(err) }
  let recording_kind = @model.recording_kind_enum_of(recording_text) catch {
    err => die_engine_recording(err, next_rec_path)
  }
  let next_contract_signed = gate_verify_contract(fs, dir, unit, manifest) catch {
    _ => false
  }
  let (next_ob_analysis, next_ob_unit, next_ob_target, next_ob_observed) = analyze_unit_coverage(
    fs,
    dir,
    unit,
    path_roots,
    target?=target_opt,
    strict=parsed.has_flag("strict"),
  ) catch {
    err => die_engine(err)
  }
  let next_session_entries = @model.load_session_entry_counts(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let next_obligations = @model.build_obligations_report(
    unit=next_ob_unit,
    target=next_ob_target,
    coverage=next_ob_analysis.coverage(),
    error_covered=next_ob_analysis.error_covered(),
    evidence=next_ob_analysis.evidence(),
    observed=next_ob_observed,
    fuzz=fuzz_scoped,
    contract_signed=next_contract_signed,
    session_entries?=next_session_entries,
  )
  let steps = @model.plan_next_steps(
    unit~,
    verdict=verdict_text,
    not_proven=evaluation.not_proven(),
    fuzz=fuzz_scoped,
    port_declared~,
    dir~,
    kind=recording_kind,
    target?=target_opt,
    strict=parsed.has_flag("strict"),
    float_tolerance?=parsed.flag("float-tolerance"),
    port?=parsed.flag("port"),
    contract_signed=next_contract_signed,
    accepted_known_diffs=next_accepted,
    unproven_obligations=next_obligations.unproven(),
  )
  // W177 / CS-182：next --trace（ER-11）：逐 action 轨迹行写 stderr（无逐动作计时，ms=na）
  if parsed.has_flag("trace") {
    let no_timings : Array[Int64] = []
    let observed_text = diagnose_observed_text(fs, dir, unit, target_opt)
    let trace_rows = @model.trace_lines(
      recording_text,
      observed_text,
      evaluation.cases(),
      no_timings,
    )
    for row in trace_rows {
      eprint_line("moonbit-anything: trace " + row)
    }
  }
  if parsed.has_flag("json") {
    println(
      @model.next_json(
        unit~,
        target~,
        verdict=verdict_text,
        fuzz=fuzz_scoped,
        steps~,
      ).stringify(indent=2),
    )
  } else {
    println(
      "next: unit=" + unit + " target=" + target + " verdict=" + verdict_text,
    )
    let mut index = 1
    for step in steps {
      println(index.to_string() + ". [" + step.id() + "] " + step.reason())
      println("   run: " + step.command())
      index = index + 1
    }
  }
  // W160 / CS-165：next --diagnose 成功写诊断包（counts 来自 evaluation）
  if parsed.has_flag("diagnose") {
    let diag_manifest_json : Json? = Some(@model.manifest_summary_of(manifest))
    let recent = @model.diagnostics_recent_cases(
      diagnose_observed_text(fs, dir, unit, target_opt),
      evaluation.cases(),
    )
    write_diagnostics_success(
      unit~,
      target~,
      dir~,
      manifest_summary=diag_manifest_json,
      counts=evaluation.counts(),
      recent_cases=recent,
    )
  }
  exit_with(0)
}

///|
/// `drift <unit> --original <entry>`：原程序漂移检测（`--trace` / `--diagnose`，CS-164）。
async fn cmd_drift(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let ctx = unit_context(parsed)
  let unit = ctx.unit
  let dir = ctx.dir
  if parsed.has_flag("diagnose") {
    diagnose_begin(unit, dir)
  }
  let drift_options = @model.resolve_drift_options(parsed) catch {
    err => die_engine(err)
  }
  let original_entry = drift_options.original()
  let timeout_ms = drift_options.timeout_ms()
  // W158 / CS-163：数值比较容差（同 CS-42）
  let float_tolerance = @model.resolve_float_tolerance(
    parsed.flag("float-tolerance"),
  ) catch {
    err => die_engine(err)
  }
  let ctx = ctx.with_target(parsed, "drift")
  let fs = ctx.fs
  let target_opt = ctx.target
  let watch_files = @model.manifest_watch_files(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let (drift_rec_path, _) = resolve_unit_paths(fs, dir, unit, target_opt)
  let recording_text = fs.read(drift_rec_path) catch { err => die_engine(err) }
  let recording_lines = @model.split_text_lines(recording_text)
  if recording_lines.length() == 0 {
    die_engine(@model.error_invalid_format("recording", "录制不能为空"))
  }
  let header = @model.parse_header(recording_lines[0]) catch {
    err => die_engine_recording(err, drift_rec_path)
  }
  // W215 / CS-204：存在 session.json 时校验会话录制（header/entry 归属）
  @model.validate_session_if_present(fs, dir, unit, recording_text) catch {
    err => die_engine_recording(err, drift_rec_path)
  }
  note_error_target(header.target())
  let drift_timings : Array[Int64] = []
  let observed_lines = @harness.replay_to_observed_native(
    recording_text,
    original_entry,
    timeout_ms,
    watch_files~,
    roots=path_roots,
    timings=drift_timings,
  ) catch {
    err => die_engine(err)
  }
  let diffs = @model.diff_recordings(
    recording_lines,
    observed_lines,
    roots=path_roots,
    strict=parsed.has_flag("strict"),
    tolerance=float_tolerance,
  ) catch {
    err => die_engine(err)
  }
  // W159 / CS-164：drift --trace（ER-11）：逐 action 轨迹行写 stderr
  if parsed.has_flag("trace") {
    let trace_rows = @model.trace_lines(
      recording_text,
      observed_lines.join("\n") + "\n",
      diffs,
      drift_timings,
    )
    for row in trace_rows {
      eprint_line("moonbit-anything: trace " + row)
    }
  }
  let cases = if recording_lines.length() > 1 {
    recording_lines.length() - 1
  } else {
    0
  }
  if parsed.has_flag("json") {
    println(
      @model.drift_report_json(
        unit=header.unit(),
        target=header.target(),
        cases~,
        diffs~,
      ).stringify(indent=2),
    )
  } else {
    let pairs = @model.drift_case_pairs(diffs)
    println(
      @model.drift_summary_line(
        unit=header.unit(),
        target=header.target(),
        cases~,
        drifted=pairs.length(),
      ),
    )
    for pair in pairs {
      println("drift case " + pair.0 + ": " + pair.1)
    }
  }
  // W159 / CS-164：drift --diagnose 成功写入诊断包（counts = cases/matched/drifted）
  if parsed.has_flag("diagnose") {
    let diag_manifest : @model.Manifest? = Some(
      load_manifest_checked(fs, dir, unit),
    ) catch {
      _ => {
        let none : @model.Manifest? = None
        none
      }
    }
    let diag_manifest_json : Json? = match diag_manifest {
      Some(m) => Some(@model.manifest_summary_of(m))
      None => None
    }
    let drifted_cases = @model.drift_case_pairs(diffs).length()
    let matched = if cases > drifted_cases { cases - drifted_cases } else { 0 }
    let counts = @model.Counts::new(cases, matched, drifted_cases, 0, 0)
    let recent = @model.diagnostics_recent_cases(
      observed_lines.join("\n") + "\n",
      diffs,
    )
    write_diagnostics_success(
      unit=header.unit(),
      target=header.target(),
      dir~,
      manifest_summary=diag_manifest_json,
      counts~,
      recent_cases=recent,
    )
  }
  exit_with(if diffs.length() > 0 { 1 } else { 0 })
}

///|
/// W185 / CS-187 / CS-192：`obligations <unit>` —— 只读已有证据推导行为义务清单。
/// 不构建、不回放、不发网络；存在 `unproven` 义务时退出码 1（全部 proven/excluded → 0）。
fn cmd_obligations(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let ctx = unit_context(parsed)
  let ctx = ctx.with_target(parsed, "obligations")
  let unit = ctx.unit
  let dir = ctx.dir
  let fs = ctx.fs
  let target_opt = ctx.target
  let (analysis, rec_unit, rec_target, observed_present) = analyze_unit_coverage(
    fs,
    dir,
    unit,
    path_roots,
    target?=target_opt,
    strict=parsed.has_flag("strict"),
  ) catch {
    err => die_engine(err)
  }
  note_error_target(rec_target)
  let fuzz_scoped = @model.load_fuzz_summary(fs, dir, unit, target=rec_target) catch {
    err => die_engine(err)
  }
  let manifest = load_manifest_checked(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let contract_signed = gate_verify_contract(fs, dir, unit, manifest) catch {
    err => die_engine(err)
  }
  let session_entries = @model.load_session_entry_counts(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let report = @model.build_obligations_report(
    unit=rec_unit,
    target=rec_target,
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=observed_present,
    fuzz=fuzz_scoped,
    contract_signed~,
    session_entries?,
  )
  if parsed.has_flag("json") {
    println(report.json().stringify(indent=2))
  } else {
    println(
      @model.obligations_summary_line(
        unit=rec_unit,
        target=rec_target,
        proven=report.proven(),
        unproven=report.unproven(),
        excluded=report.excluded(),
      ),
    )
    for line in report.lines() {
      println(line)
    }
  }
  if report.unproven() > 0 {
    exit_with(1)
  }
  exit_with(0)
}

///|
/// W187 / CS-188 / ADR-0019：`prove <unit>` —— 证明汇总裁决（契约 + 评估 + 义务 + 构建证据）。
/// 声明端口包时复用 `gate_build_test` 作为 `build` 义务；不隐式回放端口程序、不发网络。
/// `verdict=proven` 退出 0，否则 1。
async fn cmd_prove(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let ctx = unit_context(parsed)
  let ctx = ctx.with_target(parsed, "prove")
  let unit = ctx.unit
  let dir = ctx.dir
  let fs = ctx.fs
  let target_opt = ctx.target
  let accepted = @model.resolve_accepted_count(
    parsed.flag("accept-known-diffs"),
  ) catch {
    err => die_engine(err)
  }
  let float_tolerance = @model.resolve_float_tolerance(
    parsed.flag("float-tolerance"),
  ) catch {
    err => die_engine(err)
  }
  let target_name = match target_opt {
    Some(t) => t
    None => recording_header_target(fs, dir) catch { err => die_engine(err) }
  }
  note_error_target(target_name)
  let fuzz_scoped = @model.load_fuzz_summary(fs, dir, unit, target=target_name) catch {
    err => die_engine(err)
  }
  let manifest = load_manifest_checked(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let contract_signed = gate_verify_contract(fs, dir, unit, manifest) catch {
    err => die_engine(err)
  }
  let port_dir = @model.resolve_port_dir(parsed.flag("port"), manifest.port())
  let port_source = resolve_port_source(port_dir, None, fs)
  let moon_version = resolve_moon_version_now()
  let evaluation = @model.run_unit(
    fs,
    dir,
    unit,
    true,
    true,
    moon_version~,
    mbt_any_version=@model.mbt_any_version(),
    accepted_count=accepted,
    allow_fallback=false,
    target?=target_opt,
    tolerance=float_tolerance,
    roots=path_roots,
    strict=parsed.has_flag("strict"),
    port_source?,
    fuzz=fuzz_scoped,
  ) catch {
    err => die_engine(err)
  }
  let build_evidence : @model.BuildEvidence = match port_dir {
    None => @model.BuildEvidence::new(false, false, target_name, "")
    Some(_) => {
      let build_target = @model.resolve_port_target(
        manifest.port_target(),
        target_name,
      )
      let (build_ok, tests_ok, detail) = gate_build_test(port_dir, build_target)
      @model.BuildEvidence::new(
        true,
        build_ok && tests_ok,
        build_target,
        detail,
      )
    }
  }
  let (analysis, rec_unit, rec_target, observed_present) = analyze_unit_coverage(
    fs,
    dir,
    unit,
    path_roots,
    target?=target_opt,
    strict=parsed.has_flag("strict"),
  ) catch {
    err => die_engine(err)
  }
  let obligation_session_entries = @model.load_session_entry_counts(
    fs, dir, unit,
  ) catch {
    err => die_engine(err)
  }
  let obligations = @model.build_obligations_report(
    unit=rec_unit,
    target=rec_target,
    coverage=analysis.coverage(),
    error_covered=analysis.error_covered(),
    evidence=analysis.evidence(),
    observed=observed_present,
    fuzz=fuzz_scoped,
    contract_signed~,
    build=build_evidence,
    session_entries?=obligation_session_entries,
  )
  let (proof_rec_path, proof_obs_path) = resolve_unit_paths(
    fs, dir, unit, target_opt,
  )
  let evidence_refs : Array[String] = [@model.manifest_file()]
  if fs.exists(proof_rec_path) {
    evidence_refs.push(proof_rec_path)
  }
  if fs.exists(proof_obs_path) {
    evidence_refs.push(proof_obs_path)
  }
  if fs.exists(dir + "/contract.json") {
    evidence_refs.push(dir + "/contract.json")
  }
  let kd_path = dir + "/" + @model.known_diffs_file()
  if fs.exists(kd_path) {
    evidence_refs.push(kd_path)
  }
  for name in @model.fuzz_evidence_files(fs, dir, manifest.targets()) {
    evidence_refs.push(dir + "/" + name)
  }
  let proof = @model.build_proof_report(
    unit=rec_unit,
    target=rec_target,
    evaluation~,
    obligations~,
    contract_signed~,
    build=build_evidence,
    evidence_refs~,
    moon_version~,
    mbt_any_version=@model.mbt_any_version(),
  )
  match parsed.flag("report") {
    Some(path) =>
      @model.write_text_file(path, proof.json().stringify(indent=2) + "\n") catch {
        err => die_io("无法写入 " + path + ": " + err.message())
      }
    None => ()
  }
  if parsed.has_flag("json") {
    println(proof.json().stringify(indent=2))
  } else {
    println(
      "prove: unit=" +
      rec_unit +
      " target=" +
      rec_target +
      " verdict=" +
      proof.verdict(),
    )
    if proof.not_proven().length() > 0 {
      println("未证明：")
      for line in proof.not_proven() {
        println("  - " + line)
      }
    }
    println(
      "obligations: proven=" +
      obligations.proven().to_string() +
      " unproven=" +
      obligations.unproven().to_string() +
      " excluded=" +
      obligations.excluded().to_string(),
    )
    let build_line = if build_evidence.checked() {
      if build_evidence.ok() {
        "proven"
      } else {
        "fail"
      }
    } else {
      "unproven"
    }
    println("build: " + build_line + " target=" + build_evidence.target())
  }
  if proof.verdict() == "proven" {
    exit_with(0)
  } else {
    exit_with(1)
  }
}
