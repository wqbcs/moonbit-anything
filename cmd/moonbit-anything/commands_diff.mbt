///|
/// W169 / CS-174：cmd 层核心裁决类子命令实现（`diff` / `gate`）。
/// 从 `main.mbt` 迁出；签名 `(parsed, path_roots)`，命令名由 `parsed.command()` 取得
/// （`is_gate = command == "gate"`），main 只保留分发一行（约定见 extending.md §1）。

///|
/// `diff|gate <unit>`：单 target / `--target all` 回放比对、gate 构建/测试与契约校验、
/// 投影（junit/tap/sarif/ctrf）、`--report`、`--trace`、`--diagnose`。
async fn cmd_diff_gate(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let command = parsed.command().to_string()
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    die(2, "缺少 unit 名")
  }
  let unit = positionals[0]
  g_error_mode.unit = unit
  let is_gate = command == "gate"
  let mut all_targets = false
  let mut single_target : String? = None
  match parsed.flag("target") {
    None => ()
    Some(value) =>
      if value == "all" {
        if parsed.has_flag("replay") {
          die(
            2, "--target all 不能与 --replay 同用（请按单个 target 各跑一次）",
          )
        }
        for
          projection in [
            "report-junit", "report-tap", "report-sarif", "report-ctrf",
          ] {
          if parsed.has_flag(projection) {
            die(
              2,
              "--target all 暂不支持 --" +
              projection +
              " 投影（请按单个 target 各跑一次）",
            )
          }
        }
        if parsed.has_flag("diagnose") {
          die(
            2, "--target all 暂不支持 --diagnose（请按单个 target 各跑一次）",
          )
        }
        if parsed.has_flag("trace") {
          die(
            2, "--target all 暂不支持 --trace（请按单个 target 各跑一次）",
          )
        }
        all_targets = true
      } else if value == "js" || value == "native" {
        single_target = Some(value)
      } else if value == "wasm-gc" {
        die(
          2, "--target wasm-gc 为 v0.2 实验（PM-02）；v0.1 支持 js/native（diff/gate 另支持 all）",
        )
      } else {
        die(
          2,
          "未知的 --target: " +
          value +
          "（可用: js/native，diff/gate 另支持 all）",
        )
      }
  }
  let dir = resolve_dir_for(parsed, unit)
  // W110 / CS-115：ER-15 错误报告 target 回填（显式 --target 优先；未指定时取录制 header）
  if all_targets {
    ()
  } else {
    match single_target {
      Some(t) => g_error_mode.target = t
      None => {
        let base_fs = @model.default_filesystem()
        let guessed = recording_header_target(base_fs, dir) catch { _ => "" }
        note_error_target(guessed)
      }
    }
  }
  // W155 / CS-160：ER-12 错误退出路径也落诊断包——先记住上下文并预取探测值
  if parsed.has_flag("diagnose") && !all_targets {
    diagnose_begin(unit, dir)
  }
  let accepted = @model.resolve_accepted_count(
    parsed.flag("accept-known-diffs"),
  ) catch {
    err => die_engine(err)
  }
  // IP-06：--replay <entry> 用 MoonBit 内建回放器生成本次 observed（不写盘）
  // W56：按默认录制/观测路径解析结果覆盖 observed（支持单 target 自定义 recordings[T]）
  let mut replay_observed_path = dir + "/observed.jsonl"
  let replay_timings : Array[Int64] = []
  let observed_override : Array[String]? = match parsed.flag("replay") {
    Some(entry) => {
      let timeout_ms = match parsed.flag("timeout") {
        Some(raw) =>
          @string.parse_int(raw) catch {
            _ => die(2, "--timeout 需要正整数（毫秒）")
          }
        None => 30000
      }
      if timeout_ms <= 0 {
        die(2, "--timeout 需要正整数（毫秒）")
      }
      let replay_fs = @model.default_filesystem()
      let (recording_path, observed_path) = match single_target {
        Some(t) => {
          let manifest_text = replay_fs.read(dir + "/" + @model.manifest_file()) catch {
            err => die_engine(err)
          }
          let manifest = @model.parse_manifest(manifest_text, unit) catch {
            err => die_engine(err)
          }
          let name = match manifest.recording_for(t) {
            Some(file) => file
            None => @model.recording_file()
          }
          let specific = "observed." + t + ".jsonl"
          let obs = if replay_fs.exists(dir + "/" + specific) {
            specific
          } else {
            @model.observed_file()
          }
          (dir + "/" + name, dir + "/" + obs)
        }
        None =>
          default_recording_paths(replay_fs, dir) catch {
            err => die_engine(err)
          }
      }
      let replay_watch_files = @model.manifest_watch_files(replay_fs, dir, unit) catch {
        err => die_engine(err)
      }
      let recording_text = replay_fs.read(recording_path) catch {
        err => die_engine(err)
      }
      replay_observed_path = observed_path
      let replay_started = @async.now()
      progress_begin("replay")
      let replayed = @harness.replay_to_observed_native(
        recording_text,
        entry,
        timeout_ms,
        watch_files=replay_watch_files,
        roots=path_roots,
        timings=replay_timings,
      ) catch {
        err => die_engine_recording(err, recording_path)
      }
      progress_end("replay", replay_started)
      Some(replayed)
    }
    None => None
  }
  let moon_version = resolve_moon_version_now()
  let base_fs = @model.default_filesystem()
  let fs = match observed_override {
    Some(lines) =>
      base_fs.with_override(replay_observed_path, lines.join("\n") + "\n")
    None => base_fs
  }
  let max_report = @model.resolve_max_report(parsed.flag("max-report")) catch {
    err => die_engine(err)
  }
  let float_tolerance = @model.resolve_float_tolerance(
    parsed.flag("float-tolerance"),
  ) catch {
    err => die_engine(err)
  }
  // CS-23 / CT-03：gate 先取 manifest（端口包目录 + 录制列表），再做契约校验
  let gate_manifest : @model.Manifest? = if is_gate {
    Some(load_manifest_checked(fs, dir, unit) catch { err => die_engine(err) })
  } else {
    None
  }
  let port_dir : String? = match gate_manifest {
    Some(manifest) =>
      @model.resolve_port_dir(parsed.flag("port"), manifest.port())
    None => None
  }
  let manifest_port_target : String? = match gate_manifest {
    Some(manifest) => manifest.port_target()
    None => None
  }
  // W44 / CS-56 / VR-19：定位端口源码（manifest.port 目录 / --replay JS 入口）供硬编码检测
  let source_manifest : @model.Manifest? = match gate_manifest {
    Some(manifest) => Some(manifest)
    None =>
      Some(
        load_manifest_checked(fs, dir, unit) catch {
          err => die_engine(err)
        },
      )
  }
  let source_port_dir : String? = match source_manifest {
    Some(manifest) =>
      @model.resolve_port_dir(
        if is_gate {
          parsed.flag("port")
        } else {
          None
        },
        manifest.port(),
      )
    None => None
  }
  let port_source : String? = resolve_port_source(
    source_port_dir,
    parsed.flag("replay"),
    fs,
  )
  let mut contract_signed = true
  match gate_manifest {
    Some(manifest) =>
      contract_signed = gate_verify_contract(fs, dir, unit, manifest) catch {
        err => die_engine_file(err, "contract.json")
      }
    None => ()
  }
  // fuzz 证据按 target 分文件（W34 / CS-46）；单 target 路径先解析评估 target
  // W54 / CS-22：--target all 逐 target 读 manifest.recordings[T]，不要求默认 recording.jsonl
  let gate_eval_target = if command == "gate" && !all_targets {
    match single_target {
      Some(t) => t
      None => recording_header_target(fs, dir) catch { err => die_engine(err) }
    }
  } else {
    ""
  }
  // CS-29 / VR-26 ④：gate 读取 fuzz 证据（目标级优先，回退 legacy；缺失 → 未跑；非法 → InvalidFormat 4）
  let fuzz_summary = if command == "gate" {
    if all_targets {
      @model.FuzzSummary::none()
    } else {
      @model.load_fuzz_summary(fs, dir, unit, target=gate_eval_target) catch {
        err => die_engine(err)
      }
    }
  } else {
    @model.FuzzSummary::none()
  }
  // gate --target all（VR-29 / CS-22）：对 manifest 每个 target 各评估一次，分组报告 + 最差 verdict
  if all_targets {
    let manifest = load_manifest_checked(fs, dir, unit) catch {
      err => die_engine(err)
    }
    let targets = manifest.targets()
    if targets.length() == 0 {
      die(2, "manifest.targets 为空；请先 record（MF-07）")
    }
    let names : Array[String] = []
    let evaluations : Array[@model.Evaluation] = []
    let grouped : Array[(String, Json)] = []
    let mut any_experimental = false
    for t in targets {
      g_error_mode.target = t
      let target_fuzz = if is_gate {
        @model.load_fuzz_summary(fs, dir, unit, target=t) catch {
          err => die_engine(err)
        }
      } else {
        @model.FuzzSummary::none()
      }
      let stage_port_target = @model.resolve_port_target(
        manifest_port_target, t,
      )
      let (stage_build_ok, stage_tests_ok, stage_build_detail) = if is_gate {
        gate_build_test(port_dir, stage_port_target)
      } else {
        (true, true, "")
      }
      let ev = @model.run_unit(
        fs,
        dir,
        unit,
        stage_build_ok,
        stage_tests_ok,
        moon_version~,
        mbt_any_version=@model.mbt_any_version(),
        accepted_count=accepted,
        allow_fallback=parsed.has_flag("allow-fallback"),
        strict=parsed.has_flag("strict"),
        target=t,
        build_detail=stage_build_detail,
        fuzz=target_fuzz,
        tolerance=float_tolerance,
        roots=path_roots,
        port_source?,
        stage_hook=stage_progress_event,
      ) catch {
        err => die_engine(err)
      }
      if is_gate {
        match port_dir {
          None => append_gate_build_gap(ev)
          Some(_) => append_gate_port_target_note(ev, t, stage_port_target)
        }
        if !contract_signed {
          append_gate_contract_gap(ev)
        }
      }
      if parsed.flag("replay") is None {
        append_evaluation_note(
          ev, "观测来源：磁盘 observed.jsonl（未用 --replay 重新生成；observed 不在契约保护范围，CT-05）",
        )
      }
      names.push(t)
      evaluations.push(ev)
      let target_experimental = experimental_for_report_target(t)
      if target_experimental {
        any_experimental = true
      }
      grouped.push(
        (
          t,
          @model.mark_experimental(
            @model.limit_report_diffs(ev.report(), max_report),
            target_experimental,
          ),
        ),
      )
    }
    let (overall, group_json) = @model.group_target_reports(
      unit~,
      targets=grouped,
    )
    let group_json = @model.mark_experimental(group_json, any_experimental)
    if parsed.has_flag("json") {
      println(group_json.stringify(indent=2))
    } else {
      for i in 0..<names.length() {
        print_human(unit, evaluations[i], target=names[i])
        if experimental_for_report_target(names[i]) {
          println(experimental_human_line())
        }
        for line in @model.human_diff_lines(evaluations[i].cases(), max_report) {
          println(line)
        }
      }
    }
    match parsed.flag("report") {
      Some(path) =>
        @model.write_text_file(path, group_json.stringify(indent=2)) catch {
          err => die_engine(err)
        }
      None => ()
    }
    exit_with(exit_code_for(overall))
  }
  // W110 / CS-115：target 已在分支开头由 --target 或录制 header 回填
  // IP-19 / CS-23 / CS-49：gate 声明端口包时先做 moon build/test（每 target 一次）；
  // 构建 target 取 manifest.port_target，缺省沿用评估 target
  let gate_port_target = if command == "gate" {
    let stage_target = match single_target {
      Some(t) => t
      None => recording_header_target(fs, dir) catch { err => die_engine(err) }
    }
    @model.resolve_port_target(manifest_port_target, stage_target)
  } else {
    ""
  }
  let (stage_build_ok, stage_tests_ok, stage_build_detail) = if command ==
    "gate" {
    gate_build_test(port_dir, gate_port_target)
  } else {
    (true, true, "")
  }
  let evaluation = match single_target {
    Some(t) =>
      @model.run_unit(
        fs,
        dir,
        unit,
        stage_build_ok,
        stage_tests_ok,
        moon_version~,
        mbt_any_version=@model.mbt_any_version(),
        accepted_count=accepted,
        allow_fallback=parsed.has_flag("allow-fallback"),
        strict=parsed.has_flag("strict"),
        target=t,
        build_detail=stage_build_detail,
        fuzz=fuzz_summary,
        tolerance=float_tolerance,
        roots=path_roots,
        port_source?,
        stage_hook=stage_progress_event,
      ) catch {
        err => die_engine(err)
      }
    None =>
      @model.run_unit(
        fs,
        dir,
        unit,
        stage_build_ok,
        stage_tests_ok,
        moon_version~,
        mbt_any_version=@model.mbt_any_version(),
        accepted_count=accepted,
        allow_fallback=parsed.has_flag("allow-fallback"),
        strict=parsed.has_flag("strict"),
        build_detail=stage_build_detail,
        fuzz=fuzz_summary.for_target(gate_eval_target),
        tolerance=float_tolerance,
        roots=path_roots,
        port_source?,
        stage_hook=stage_progress_event,
      ) catch {
        err => die_engine(err)
      }
  }
  if command == "gate" {
    match port_dir {
      None => append_gate_build_gap(evaluation)
      Some(_) => {
        let eval_target = match single_target {
          Some(t) => t
          None => gate_eval_target
        }
        append_gate_port_target_note(evaluation, eval_target, gate_port_target)
      }
    }
    if !contract_signed {
      append_gate_contract_gap(evaluation)
    }
  }
  // W45 / CS-57 / CT-05：非 --replay 时明示 observed 来自磁盘（不在契约保护范围）
  if parsed.flag("replay") is None {
    append_evaluation_note(
      evaluation, "观测来源：磁盘 observed.jsonl（未用 --replay 重新生成；observed 不在契约保护范围，CT-05）",
    )
  }
  // W156 / CS-161：ER-11 轨迹级别（--trace）：每个 action 一行写 stderr，不打印 stdout/stderr 正文
  if parsed.has_flag("trace") {
    let (trace_rec_path, trace_obs_path) = resolve_unit_paths(
      fs, dir, unit, single_target,
    )
    let trace_recording = fs.read(trace_rec_path) catch {
      err => die_engine(err)
    }
    let trace_observed = match observed_override {
      Some(lines) => lines.join("\n") + "\n"
      None => fs.read(trace_obs_path) catch { err => die_engine(err) }
    }
    let trace_rows = @model.trace_lines(
      trace_recording,
      trace_observed,
      evaluation.cases(),
      replay_timings,
    )
    for row in trace_rows {
      eprint_line("moonbit-anything: trace " + row)
    }
  }
  let report_target = @model.report_string_field(evaluation.report(), "target")
  let report_experimental = experimental_for_report_target(report_target)
  let report_json = @model.mark_experimental(
    @model.limit_report_diffs(evaluation.report(), max_report),
    report_experimental,
  )
  if parsed.has_flag("json") {
    println(report_json.stringify(indent=2))
  } else {
    print_human(unit, evaluation)
    if report_experimental {
      println(experimental_human_line())
    }
    for line in @model.human_diff_lines(evaluation.cases(), max_report) {
      println(line)
    }
  }
  // 报告投影：--report-junit / --report-tap / --report-sarif / --report-ctrf
  let target = @model.report_string_field(evaluation.report(), "target")
  let cases = evaluation.cases()
  let not_proven = evaluation.not_proven()
  // gate --report <path>：写出完整 report@1（与 --json 同一 schema）
  match parsed.flag("report") {
    Some(path) =>
      @model.write_text_file(path, report_json.stringify(indent=2)) catch {
        err => die_io("无法写入 " + path + ": " + err.message())
      }
    None => ()
  }
  match parsed.flag("report-junit") {
    Some(path) => {
      let xml = @model.to_junit(
        unit~,
        target~,
        verdict=evaluation.verdict(),
        diffs=cases,
        not_proven~,
      )
      @model.write_text_file(path, xml) catch {
        err => die_io("无法写入 " + path + ": " + err.message())
      }
    }
    None => ()
  }
  match parsed.flag("report-tap") {
    Some(path) => {
      let tap = @model.to_tap(
        unit~,
        target~,
        verdict=evaluation.verdict(),
        diffs=cases,
        not_proven~,
      )
      @model.write_text_file(path, tap) catch {
        err => die_io("无法写入 " + path + ": " + err.message())
      }
    }
    None => ()
  }
  match parsed.flag("report-sarif") {
    Some(path) => {
      let sarif = @model.to_sarif(
        unit~,
        target~,
        verdict=evaluation.verdict(),
        diffs=cases,
      )
      @model.write_text_file(path, sarif.stringify(indent=2)) catch {
        err => die_io("无法写入 " + path + ": " + err.message())
      }
    }
    None => ()
  }
  match parsed.flag("report-ctrf") {
    Some(path) => {
      let ctrf = @model.to_ctrf(
        unit~,
        target~,
        verdict=evaluation.verdict(),
        diffs=cases,
        not_proven~,
      )
      @model.write_text_file(path, ctrf.stringify(indent=2)) catch {
        err => die_io("无法写入 " + path + ": " + err.message())
      }
    }
    None => ()
  }
  // W153 / CS-158：ER-12/ER-13 诊断包（--diagnose 写出 <unit>/diagnostics.json）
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
    let (_, diag_obs_path) = resolve_unit_paths(fs, dir, unit, single_target)
    let diag_observed = fs.read(diag_obs_path) catch { _ => "" }
    let diag_recent = @model.diagnostics_recent_cases(
      diag_observed,
      evaluation.cases(),
    )
    write_diagnostics_success(
      unit~,
      target~,
      dir~,
      manifest_summary=diag_manifest_json,
      counts=evaluation.counts(),
      recent_cases=diag_recent,
    )
  }
  exit_with(exit_code_for(evaluation.verdict()))
}
