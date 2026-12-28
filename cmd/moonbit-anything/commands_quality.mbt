///|
/// W166 / CS-171：cmd 层证据强度类子命令实现（contract / reduce / mutate / bench）。
/// 从 `main.mbt` 迁出；签名与 `commands_evidence.mbt` 一致（需要时带 `path_roots`），
/// main 只保留分发一行（约定见 extending.md §1）。

///|
/// `contract <unit> [--write]`：录制/观测/manifest/证据的契约签名与校验（CT-03/CT-05）。
fn cmd_contract(parsed : @model.ParsedArgs) -> Unit {
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    die(2, "缺少 unit 名")
  }
  let unit = positionals[0]
  g_error_mode.unit = unit
  let dir = resolve_dir_for(parsed, unit)
  let fs = @model.default_filesystem()
  let manifest = load_manifest_checked(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let files : Array[(String, String)] = []
  let seen : Array[String] = []
  for t in manifest.targets() {
    match manifest.recording_for(t) {
      Some(name) =>
        if !seen.contains(name) {
          seen.push(name)
          let p = dir + "/" + name
          let text = fs.read(p) catch { err => die_engine(err) }
          files.push((name, text))
        }
      None => ()
    }
  }
  if files.length() == 0 {
    die(2, "manifest.targets 为空；请先 record（MF-07）")
  }
  // W53 / CT-05：manifest.json 本身纳入契约保护
  let manifest_text_for_contract = fs.read(dir + "/" + @model.manifest_file()) catch {
    err => die_engine(err)
  }
  files.push((@model.manifest_file(), manifest_text_for_contract))
  let kd_path = dir + "/" + @model.known_diffs_file()
  if fs.exists(kd_path) {
    let kd = fs.read(kd_path) catch { err => die_engine(err) }
    files.push((@model.known_diffs_file(), kd))
  }
  for name in @model.fuzz_evidence_files(fs, dir, manifest.targets()) {
    let content = fs.read(dir + "/" + name) catch { err => die_engine(err) }
    files.push((name, content))
  }
  let contract_path = dir + "/contract.json"
  let protected_names : Array[String] = []
  for pair in files {
    protected_names.push(pair.0)
  }
  if parsed.has_flag("write") {
    @model.write_text_file(contract_path, @model.contract_text(unit, files)) catch {
      err => die_io("无法写入 " + contract_path + ": " + err.message())
    }
    if parsed.has_flag("json") {
      let empty : Array[String] = []
      println(
        @model.contract_report_json(
          unit~,
          mode="write",
          files=protected_names,
          mismatches=empty,
        ).stringify(indent=2),
      )
    } else {
      println(
        "contract: wrote " +
        contract_path +
        " (" +
        files.length().to_string() +
        " file(s))",
      )
    }
    exit_with(0)
  }
  if !fs.exists(contract_path) {
    die_with(
      2,
      "not-found",
      "未找到 contract.json；先运行 contract " +
      unit +
      " --dir " +
      dir +
      " --write",
      context=[("file", "contract.json")],
    )
  }
  let contract_text = fs.read(contract_path) catch { err => die_engine(err) }
  let mismatches = @model.verify_contract(contract_text, unit, files) catch {
    err => die_engine_file(err, "contract.json")
  }
  if mismatches.length() > 0 {
    die_with(
      4,
      "contract-mismatch",
      "contract 校验失败（" +
      mismatches.length().to_string() +
      " 项）：" +
      mismatches.join("；") +
      "；若为有意修改请运行 contract --write 或重新 record",
      context=[("file", "contract.json")],
    )
  }
  if parsed.has_flag("json") {
    println(
      @model.contract_report_json(
        unit~,
        mode="check",
        files=protected_names,
        mismatches~,
      ).stringify(indent=2),
    )
  } else {
    println("contract: ok (" + files.length().to_string() + " file(s))")
  }
  exit_with(0)
}

///|
/// `reduce <unit> --original --port --out`：差分归约（one-shot / stateful / HTTP，RD）。
async fn cmd_reduce(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    die(2, "缺少 unit 名")
  }
  let unit = positionals[0]
  g_error_mode.unit = unit
  let dir = resolve_dir_for(parsed, unit)
  let original_entry = match parsed.flag("original") {
    Some(path) => path
    None => die(2, "reduce 需要 --original <entry>")
  }
  let port_entry = match parsed.flag("port") {
    Some(path) => path
    None => die(2, "reduce 需要 --port <entry>")
  }
  let out_path = match parsed.flag("out") {
    Some(path) => path
    None => die(2, "reduce 需要 --out <reduction.json>")
  }
  let budget = match parsed.flag("budget") {
    Some(raw) => {
      let value : Int32 = @string.parse_int(raw) catch {
        _ => die(2, "--budget 需要正整数")
      }
      if value <= 0 {
        die(2, "--budget 需要正整数")
      }
      value
    }
    None => 50
  }
  let per_input = fuzz_per_input(parsed)
  let float_tolerance = @model.resolve_float_tolerance(
    parsed.flag("float-tolerance"),
  ) catch {
    err => die_engine(err)
  }
  let fs = @model.default_filesystem()
  let target_opt = optional_single_target(parsed, "reduce")
  match target_opt {
    Some(t) => g_error_mode.target = t
    None => ()
  }
  let watch_files = @model.manifest_watch_files(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let (fuzz_rec_path, _) = resolve_unit_paths(fs, dir, unit, target_opt)
  let recording_text = fs.read(fuzz_rec_path) catch { err => die_engine(err) }
  let lines = @model.split_text_lines(recording_text)
  if lines.length() > 0 {
    let reduce_header = @model.parse_header(lines[0]) catch {
      err => die_engine_recording(err, fuzz_rec_path)
    }
    note_error_target(reduce_header.target())
  }
  let plan_text = @model.build_fuzz_plan(lines, per_input~) catch {
    err => die_engine_recording(err, fuzz_rec_path)
  }
  let plan_is_stateful = @model.plan_is_stateful(plan_text) catch { _ => false }
  let plan_is_http = @model.plan_is_http(plan_text) catch { _ => false }
  let timeout_ms = 30000
  let watch_base_list = @model.watch_bases(
    recording_text,
    plan_text~,
    roots=path_roots,
  )
  let watch_before = watch_snapshot_bases(watch_base_list, watch_files)
  let original_lines = @harness.replay_plan_native(
    recording_text,
    plan_text,
    original_entry,
    timeout_ms,
    watch_files~,
    roots=path_roots,
  ) catch {
    err => die_engine(err)
  }
  watch_restore_bases(watch_files, watch_before)
  let port_lines = @harness.replay_plan_native(
    recording_text,
    plan_text,
    port_entry,
    timeout_ms,
    watch_files~,
    roots=path_roots,
  ) catch {
    err => die_engine(err)
  }
  watch_restore_bases(watch_files, watch_before)
  let result = if plan_is_http {
    let actions = @model.parse_http_plan_actions(plan_text) catch {
      err => die_engine(err)
    }
    reduce_http_plan_divergence(
      unit,
      recording_text,
      actions,
      original_lines,
      port_lines,
      original_entry,
      port_entry,
      timeout_ms,
      budget,
      float_tolerance,
      parsed.has_flag("strict"),
    )
  } else if plan_is_stateful {
    let actions = @model.parse_stateful_plan_actions(plan_text) catch {
      err => die_engine(err)
    }
    reduce_stateful_plan_divergence(
      unit,
      recording_text,
      actions,
      original_lines,
      port_lines,
      original_entry,
      port_entry,
      timeout_ms,
      budget,
      float_tolerance,
      parsed.has_flag("strict"),
    )
  } else {
    let items = @model.parse_plan_items(plan_text) catch {
      err => die_engine(err)
    }
    reduce_plan_divergence(
      unit,
      recording_text,
      items,
      original_lines,
      port_lines,
      original_entry,
      port_entry,
      timeout_ms,
      budget,
      float_tolerance,
      parsed.has_flag("strict"),
      watch_files,
      path_roots,
    )
  }
  @harness.write_replay_output(out_path, result.0.stringify(indent=2) + "\n") catch {
    err => die_engine(err)
  }
  if parsed.has_flag("json") {
    println(result.0.stringify(indent=2))
  } else {
    println(
      "reduce: " +
      (if result.1 { "diverges" } else { "no-divergence" }) +
      " confirmed=" +
      result.2.to_string() +
      " evaluations=" +
      result.3.to_string() +
      "/" +
      result.4.to_string() +
      " -> " +
      out_path,
    )
  }
  exit_with(0)
}

///|
/// `mutate <unit>`：观测变异检测（基线 + 变异体是否被 diff 检出，MT）。
fn cmd_mutate(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    die(2, "缺少 unit 名")
  }
  let unit = positionals[0]
  g_error_mode.unit = unit
  let dir = resolve_dir_for(parsed, unit)
  let float_tolerance = @model.resolve_float_tolerance(
    parsed.flag("float-tolerance"),
  ) catch {
    err => die_engine(err)
  }
  let fs = @model.default_filesystem()
  let target_opt = optional_single_target(parsed, "mutate")
  match target_opt {
    Some(t) => g_error_mode.target = t
    None => ()
  }
  let (mutate_rec_path, mutate_obs_path) = resolve_unit_paths(
    fs, dir, unit, target_opt,
  )
  let recording_text = fs.read(mutate_rec_path) catch { err => die_engine(err) }
  let observed_text = fs.read(mutate_obs_path) catch { err => die_engine(err) }
  let recording_lines = @model.split_text_lines(recording_text)
  let observed_lines = @model.split_text_lines(observed_text)
  if recording_lines.length() == 0 || observed_lines.length() == 0 {
    die_engine(
      @model.error_invalid_format("recording", "录制/观测不能为空"),
    )
  }
  let header = @model.parse_header(recording_lines[0]) catch {
    err => die_engine_recording(err, mutate_rec_path)
  }
  note_error_target(header.target())
  let baseline_diffs = @model.diff_recordings(
    recording_lines,
    observed_lines,
    roots=path_roots,
    strict=parsed.has_flag("strict"),
    tolerance=float_tolerance,
  ) catch {
    err => die_engine(err)
  }
  let baseline_ok = baseline_diffs.length() == 0
  let cases = if observed_lines.length() > 1 {
    observed_lines.length() - 1
  } else {
    0
  }
  let mut total_mutants = 0
  let mut killed = 0
  let survived : Array[(String, String)] = []
  if baseline_ok {
    let mut i = 1
    while i < observed_lines.length() {
      let line = observed_lines[i]
      let parsed_line = @json.parse(line.clamped_view()) catch { _ => null }
      let case_id = match parsed_line {
        Object(map) =>
          match map.get("id") {
            Some(String(text)) => text
            _ => ""
          }
        _ => ""
      }
      let candidates = @model.observed_mutants(line)
      for pair in candidates {
        total_mutants = total_mutants + 1
        let mutated_obs : Array[String] = []
        let mut j = 0
        while j < observed_lines.length() {
          if j == i {
            mutated_obs.push(pair.1)
          } else {
            mutated_obs.push(observed_lines[j])
          }
          j = j + 1
        }
        let diffs = @model.diff_recordings(
          recording_lines,
          mutated_obs,
          roots=path_roots,
          strict=parsed.has_flag("strict"),
          tolerance=float_tolerance,
        ) catch {
          err => die_engine(err)
        }
        let mut detected = false
        for d in diffs {
          if d.case_id() == case_id {
            detected = true
          }
        }
        if detected {
          killed = killed + 1
        } else {
          survived.push((case_id, pair.0))
        }
      }
      // drop-action 变异：少一条动作必须被 diff 检出（Missing）
      total_mutants = total_mutants + 1
      let dropped_obs : Array[String] = []
      let mut k = 0
      while k < observed_lines.length() {
        if k != i {
          dropped_obs.push(observed_lines[k])
        }
        k = k + 1
      }
      let drop_diffs = @model.diff_recordings(
        recording_lines,
        dropped_obs,
        roots=path_roots,
        strict=parsed.has_flag("strict"),
        tolerance=float_tolerance,
      ) catch {
        err => die_engine(err)
      }
      let mut drop_detected = false
      for d in drop_diffs {
        if d.case_id() == case_id {
          drop_detected = true
        }
      }
      if drop_detected {
        killed = killed + 1
      } else {
        survived.push((case_id, "drop-action"))
      }
      i = i + 1
    }
  }
  if parsed.has_flag("json") {
    println(
      @model.mutation_report_json(
        unit=header.unit(),
        target=header.target(),
        baseline_ok~,
        cases~,
        mutants=total_mutants,
        killed~,
        survived~,
      ).stringify(indent=2),
    )
  } else {
    println(
      @model.mutation_summary_line(
        unit=header.unit(),
        target=header.target(),
        baseline_ok~,
        mutants=total_mutants,
        killed~,
        survived=survived.length(),
      ),
    )
    for pair in survived {
      println("survived case " + pair.0 + ": " + pair.1)
    }
  }
  exit_with(if baseline_ok && survived.length() == 0 { 0 } else { 1 })
}

///|
/// `bench <unit> --original --port [--repeat n]`：两侧回放各 repeat 次计时与一致性（BN）。
async fn cmd_bench(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    die(2, "缺少 unit 名")
  }
  let unit = positionals[0]
  g_error_mode.unit = unit
  let dir = resolve_dir_for(parsed, unit)
  let original_entry = match parsed.flag("original") {
    Some(path) => path
    None => die(2, "bench 需要 --original <entry>")
  }
  let port_entry = match parsed.flag("port") {
    Some(path) => path
    None => die(2, "bench 需要 --port <entry>")
  }
  let repeat = match parsed.flag("repeat") {
    Some(raw) => {
      let value : Int32 = @string.parse_int(raw) catch {
        _ => die(2, "--repeat 需要正整数（1..100）")
      }
      if value <= 0 || value > 100 {
        die(2, "--repeat 需要正整数（1..100）")
      }
      value
    }
    None => 3
  }
  let float_tolerance = @model.resolve_float_tolerance(
    parsed.flag("float-tolerance"),
  ) catch {
    err => die_engine(err)
  }
  let fs = @model.default_filesystem()
  let target_opt = optional_single_target(parsed, "bench")
  match target_opt {
    Some(t) => g_error_mode.target = t
    None => ()
  }
  let watch_files = @model.manifest_watch_files(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let (bench_rec_path, _) = resolve_unit_paths(fs, dir, unit, target_opt)
  let recording_text = fs.read(bench_rec_path) catch { err => die_engine(err) }
  let lines = @model.split_text_lines(recording_text)
  if lines.length() == 0 {
    die_engine(
      @model.error_with_file(
        @model.error_invalid_format("recording", "录制不能为空"),
        bench_rec_path,
      ),
    )
  }
  let header = @model.parse_header(lines[0]) catch {
    err => die_engine_recording(err, bench_rec_path)
  }
  note_error_target(header.target())
  let cases = if lines.length() > 1 { lines.length() - 1 } else { 0 }
  let timeout_ms = 30000
  let bench_watch_bases = @model.watch_bases(recording_text, roots=path_roots)
  let original_runs : Array[Int64] = []
  let port_runs : Array[Int64] = []
  let mut original_lines : Array[String] = []
  let mut port_lines : Array[String] = []
  let mut iteration = 0
  while iteration < repeat {
    let watch_before = watch_snapshot_bases(bench_watch_bases, watch_files)
    let t0 = @async.now()
    original_lines = @harness.replay_to_observed_native(
      recording_text,
      original_entry,
      timeout_ms,
      watch_files~,
      roots=path_roots,
    ) catch {
      err => die_engine(err)
    }
    original_runs.push(@async.now() - t0)
    watch_restore_bases(watch_files, watch_before)
    let t1 = @async.now()
    port_lines = @harness.replay_to_observed_native(
      recording_text,
      port_entry,
      timeout_ms,
      watch_files~,
      roots=path_roots,
    ) catch {
      err => die_engine(err)
    }
    port_runs.push(@async.now() - t1)
    watch_restore_bases(watch_files, watch_before)
    iteration = iteration + 1
  }
  let diffs = @model.diff_recordings(
    original_lines,
    port_lines,
    roots=path_roots,
    strict=parsed.has_flag("strict"),
    tolerance=float_tolerance,
  ) catch {
    err => die_engine(err)
  }
  let matched = diffs.length() == 0
  let original_stats = @model.bench_stats(original_runs)
  let port_stats = @model.bench_stats(port_runs)
  if parsed.has_flag("json") {
    println(
      @model.bench_report_json(
        unit~,
        target=header.target(),
        cases~,
        repeat~,
        original=original_stats,
        port=port_stats,
        matched~,
      ).stringify(indent=2),
    )
  } else {
    println(
      @model.bench_summary_line(
        unit~,
        target=header.target(),
        cases~,
        repeat~,
        original=original_stats,
        port=port_stats,
        matched~,
      ),
    )
  }
  exit_with(0)
}
