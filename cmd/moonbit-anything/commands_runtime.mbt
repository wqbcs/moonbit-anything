///|
/// W167 / CS-172：cmd 层运行/捕获类子命令实现（bridge / fuzz / replay）。
/// 从 `main.mbt` 迁出；签名需要时带 `path_roots`，main 只保留分发一行（约定见 extending.md §1）。

///|
/// `bridge <unit>`：录制/IR → MoonBit 端口骨架与报告（BI）。
async fn cmd_bridge(parsed : @model.ParsedArgs) -> Unit {
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    die(2, "缺少 unit 名")
  }
  let unit = positionals[0]
  g_error_mode.unit = unit
  let dir = resolve_dir_for(parsed, unit)
  let out = match parsed.flag("out") {
    Some(custom) => custom
    None => "moonbit-anything/port"
  }
  let fs = @model.default_filesystem()
  let lang = @model.resolve_bridge_lang(parsed.flag("lang")) catch {
    err => die_engine(err)
  }
  let bridge_target = @model.resolve_bridge_target(parsed.flag("target")) catch {
    err => die_engine(err)
  }
  let ir_is_mbti = match (parsed.flag("ir"), parsed.flag("entry")) {
    (Some(ir_path), _) => @model.is_mbti_path(ir_path)
    (None, Some(entry_path)) => @model.is_mbti_path(entry_path)
    _ => false
  }
  // IR 来源优先级：--ir <文件> > --entry <源文件>（MoonBit 内建提取，ADR-0010/IP-07）> 录制生成
  // W108 / CS-113：--ir 路径以 .mbti 结尾时同样走 MoonBit 接口提取器（与 --entry 一致）
  let ir_text_opt : String? = match parsed.flag("ir") {
    Some(ir_path) => {
      let source = fs.read(ir_path) catch { err => die_engine(err) }
      Some(
        if @model.is_mbti_path(ir_path) {
          @model.extract_ir_from_mbti(
            unit~,
            entry=ir_path,
            source~,
            moon_version=resolve_moon_version_now(),
          )
        } else {
          source
        },
      )
    }
    None =>
      match parsed.flag("entry") {
        Some(entry_path) => {
          let source = fs.read(entry_path) catch { err => die_engine(err) }
          Some(
            if @model.is_mbti_path(entry_path) {
              @model.extract_ir_from_mbti(
                unit~,
                entry=entry_path,
                source~,
                moon_version=resolve_moon_version_now(),
              )
            } else {
              @model.extract_ir(
                unit~,
                entry=entry_path,
                source~,
                moon_version=resolve_moon_version_now(),
              )
            },
          )
        }
        None => None
      }
  }
  let files = match ir_text_opt {
    Some(ir_text) =>
      @model.generate_port_from_ir(ir_text, unit~, target=bridge_target) catch {
        err => die_engine(err)
      }
    None => {
      // W128 / CS-133：显式 --target T 且 manifest 含 T 时按 recordings[T] 读取（多 target 可定向）
      let bridge_rec_path = @model.bridge_source_recording_path(
        fs,
        dir,
        unit,
        target?=parsed.flag("target"),
      ) catch {
        err => die_engine(err)
      }
      let recording_text = fs.read(bridge_rec_path) catch {
        err => die_engine(err)
      }
      let lines = @model.split_text_lines(recording_text)
      @model.generate_port(lines, unit~, target=bridge_target) catch {
        err => die_engine(err)
      }
    }
  }
  // W52 / MF-12：--entry/--ir 且 unit 目录存在 manifest 时，bridge 写 bridge-ir.json 并更新 manifest.bridge
  let bridge_manifest_text : String? = match ir_text_opt {
    Some(_) =>
      if fs.exists(dir + "/" + @model.manifest_file()) {
        let text = fs.read(dir + "/" + @model.manifest_file()) catch {
          err => die_engine(err)
        }
        let _ = @model.parse_manifest(text, unit) catch {
          err => die_engine(err)
        }
        if fs.exists(dir + "/bridge-ir.json") && !parsed.has_flag("force") {
          die(
            2,
            "目标已存在: " +
            dir +
            "/bridge-ir.json（用 --force 覆盖）",
          )
        }
        Some(text)
      } else {
        None
      }
    None => None
  }
  for file in files {
    let path = out + "/" + file.path()
    if fs.exists(path) && !parsed.has_flag("force") {
      die(2, "目标已存在: " + path + "（用 --force 覆盖）")
    }
    @model.write_text_file(path, file.content()) catch {
      err => die_io("无法写入 " + path + ": " + err.message())
    }
  }
  let json_output = parsed.has_flag("json")
  let mut untyped_written = false
  match ir_text_opt {
    Some(ir_text) => {
      let report = @model.untyped_report(ir_text) catch { _ => "" }
      if report != "" {
        let report_path = out + "/UNTYPED.md"
        @model.write_text_file(report_path, report) catch {
          err => die_io("无法写入 " + report_path + ": " + err.message())
        }
        untyped_written = true
        if !json_output {
          println("bridge: 存在未推断类型，见 " + report_path)
        }
      }
    }
    None => ()
  }
  match ir_text_opt {
    Some(ir_text) =>
      match bridge_manifest_text {
        Some(old_text) => {
          @model.write_text_file(dir + "/bridge-ir.json", ir_text) catch {
            err =>
              die_io(
                "无法写入 " + dir + "/bridge-ir.json: " + err.message(),
              )
          }
          let manifest_lang = if ir_is_mbti { "mbti" } else { lang }
          let updated = @model.manifest_with_bridge(
            old_text, "bridge-ir.json", manifest_lang,
          ) catch {
            err => die_engine(err)
          }
          @model.write_text_file(
            dir + "/" + @model.manifest_file(),
            updated + @model.nl(),
          ) catch {
            err =>
              die_io(
                "无法写入 " +
                dir +
                "/" +
                @model.manifest_file() +
                ": " +
                err.message(),
              )
          }
        }
        None => ()
      }
    None => ()
  }
  if json_output {
    let names : Array[String] = []
    for file in files {
      names.push(file.path())
    }
    if untyped_written {
      names.push("UNTYPED.md")
    }
    let source = match ir_text_opt {
      Some(_) => "ir"
      None => "recording"
    }
    let manifest_updated = match bridge_manifest_text {
      Some(_) => true
      None => false
    }
    println(
      @model.bridge_report_json(
        unit~,
        target=bridge_target,
        source~,
        out~,
        files=names,
        untyped=untyped_written,
        manifest_updated~,
      ).stringify(indent=2),
    )
  } else {
    println(
      "bridge: wrote " + files.length().to_string() + " file(s) -> " + out,
    )
  }
  exit_with(0)
}

///|
/// `fuzz <unit> --plan <path> [--original --port]`：生成变异计划（可选执行并写 fuzz.json）。
async fn cmd_fuzz(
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
  let per_input = fuzz_per_input(parsed)
  let float_tolerance = @model.resolve_float_tolerance(
    parsed.flag("float-tolerance"),
  ) catch {
    err => die_engine(err)
  }
  let plan_path = match parsed.flag("plan") {
    Some(path) => path
    None => die(2, "fuzz 需要 --plan <输出路径>")
  }
  let run_entries : (String, String)? = match
    (parsed.flag("original"), parsed.flag("port")) {
    (Some(original_entry), Some(port_entry)) =>
      Some((original_entry, port_entry))
    (None, None) => None
    _ => die(2, "fuzz 的 --original 与 --port 必须同时提供")
  }
  let json_output = parsed.has_flag("json")
  match (json_output, run_entries) {
    (true, None) => die(2, "fuzz 的 --json 需要 --original 与 --port")
    _ => ()
  }
  let fs = @model.default_filesystem()
  let target_opt = optional_single_target(parsed, "fuzz")
  match target_opt {
    Some(t) => g_error_mode.target = t
    None => ()
  }
  let watch_files = @model.manifest_watch_files(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let (fuzz_exec_rec_path, _) = resolve_unit_paths(fs, dir, unit, target_opt)
  let recording_text = fs.read(fuzz_exec_rec_path) catch {
    err => die_engine(err)
  }
  let lines = @model.split_text_lines(recording_text)
  if lines.length() > 0 {
    let fuzz_header = @model.parse_header(lines[0]) catch {
      err => die_engine_recording(err, fuzz_exec_rec_path)
    }
    note_error_target(fuzz_header.target())
  }
  let plan = @model.build_fuzz_plan(lines, per_input~) catch {
    err => die_engine_recording(err, fuzz_exec_rec_path)
  }
  @model.write_text_file(plan_path, plan) catch {
    err => die_io("无法写入 " + plan_path + ": " + err.message())
  }
  match run_entries {
    Some((original_entry, port_entry)) => {
      // CS-29：执行计划（原程序 vs 端口）并把汇总写入 fuzz.json
      let header = @model.parse_header(lines[0]) catch {
        err => die_engine_recording(err, fuzz_exec_rec_path)
      }
      let timeout_ms = 30000
      let watch_base_list = @model.watch_bases(
        recording_text,
        plan_text=plan,
        roots=path_roots,
      )
      let watch_before = watch_snapshot_bases(watch_base_list, watch_files)
      let original_lines = @harness.replay_plan_native(
        recording_text,
        plan,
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
        plan,
        port_entry,
        timeout_ms,
        watch_files~,
        roots=path_roots,
      ) catch {
        err => die_engine(err)
      }
      watch_restore_bases(watch_files, watch_before)
      let diffs = @model.diff_recordings(
        original_lines,
        port_lines,
        validate_handles=false,
        tolerance=float_tolerance,
        roots=path_roots,
        strict=parsed.has_flag("strict"),
      ) catch {
        err => die_engine(err)
      }
      let cases = if original_lines.length() > 0 {
        original_lines.length() - 1
      } else {
        0
      }
      let mismatches = diffs.length()
      let report_path = dir + "/" + @model.fuzz_file()
      let report_text = @model.fuzz_report_json(
        unit=header.unit(),
        target=header.target(),
        cases~,
        mismatches~,
      )
      @model.write_text_file(report_path, report_text) catch {
        err => die_io("无法写入 " + report_path + ": " + err.message())
      }
      let target_report_path = dir +
        "/" +
        @model.fuzz_target_file(header.target())
      @model.write_text_file(target_report_path, report_text) catch {
        err =>
          die_io("无法写入 " + target_report_path + ": " + err.message())
      }
      if json_output {
        println(
          @model.fuzz_report_value(
            unit=header.unit(),
            target=header.target(),
            cases~,
            mismatches~,
          ).stringify(indent=2),
        )
      } else {
        println(
          "fuzz: cases=" +
          cases.to_string() +
          " mismatches=" +
          mismatches.to_string() +
          " status=" +
          @model.fuzz_status(mismatches) +
          " -> " +
          report_path,
        )
      }
      exit_with(0)
    }
    None => ()
  }
  println(
    "fuzz: wrote plan -> " +
    plan_path +
    "（执行：moonbit-anything replay <recording> --plan <plan> --entry <port> --out <observed>）",
  )
  exit_with(0)
}

///|
/// `replay <recording.jsonl> --entry --out`：内建回放器（one-shot / --plan / --trace，CS-162）。
async fn cmd_replay(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    die(2, "replay 需要 <recording.jsonl> 路径")
  }
  let recording_path = positionals[0]
  let entry = match parsed.flag("entry") {
    Some(path) => path
    None => die(2, "replay 需要 --entry <path>")
  }
  let out_path = match parsed.flag("out") {
    Some(path) => path
    None => die(2, "replay 需要 --out <observed.jsonl>")
  }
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
  // W157 / CS-162：replay --trace 仅支持录制驱动回放（计划项无录制期望可比）
  if parsed.has_flag("trace") && parsed.flag("plan") is Some(_) {
    die(
      2, "replay --trace 仅支持录制驱动回放（与 --plan 互斥；计划回放无录制期望可比）",
    )
  }
  let fs = @model.default_filesystem()
  let watch_files : Array[String]? = match parsed.flag("watch-files") {
    Some(raw) =>
      Some(@model.parse_watch_files(raw) catch { err => die_engine(err) })
    None => {
      // W64 / CS-69：未显式提供时，自动读取录制同目录 manifest 的 watch_files
      let from_manifest = @model.manifest_watch_files(
        fs,
        parent_dir_of(recording_path),
        "",
      ) catch {
        err => die_engine(err)
      }
      if from_manifest.length() > 0 {
        Some(from_manifest)
      } else {
        None
      }
    }
  }
  let recording_text = fs.read(recording_path) catch { err => die_engine(err) }
  let replay_started = @async.now()
  progress_begin("replay")
  let replay_timings : Array[Int64] = []
  let observed_lines = match parsed.flag("plan") {
    Some(plan_path) => {
      let raw_plan = fs.read(plan_path) catch { err => die_engine(err) }
      let plan_text = @model.plan_text_maybe_input_set(raw_plan) catch {
        err => die_engine_source(err, plan_path)
      }
      @harness.replay_plan_native(
        recording_text,
        plan_text,
        entry,
        timeout_ms,
        watch_files?,
        roots=path_roots,
      ) catch {
        err =>
          match err.location() {
            "plan" | "input-set" | "input-seed" =>
              die_engine_source(err, plan_path)
            _ => die_engine_recording(err, recording_path)
          }
      }
    }
    None =>
      @harness.replay_to_observed_native(
        recording_text,
        entry,
        timeout_ms,
        watch_files?,
        roots=path_roots,
        timings=replay_timings,
      ) catch {
        err => die_engine_recording(err, recording_path)
      }
  }
  progress_end("replay", replay_started)
  @harness.write_replay_output(out_path, observed_lines.join("\n") + "\n") catch {
    err => die_engine(err)
  }
  // W157 / CS-162：replay --trace（录制驱动）：逐 action 一行写 stderr（ER-11）
  if parsed.has_flag("trace") {
    let recording_lines = @model.split_text_lines(recording_text)
    let trace_diffs = @model.diff_recordings(
      recording_lines,
      observed_lines,
      roots=path_roots,
      strict=false,
    ) catch {
      err => die_engine(err)
    }
    let trace_rows = @model.trace_lines(
      recording_text,
      observed_lines.join("\n") + "\n",
      trace_diffs,
      replay_timings,
    )
    for row in trace_rows {
      eprint_line("moonbit-anything: trace " + row)
    }
  }
  let wrote = observed_lines.length() - 1
  if parsed.has_flag("json") {
    println(@model.replay_report_json(wrote~, out=out_path).stringify(indent=2))
  } else {
    println("replay: wrote " + wrote.to_string() + " action(s) -> " + out_path)
  }
  exit_with(0)
}
