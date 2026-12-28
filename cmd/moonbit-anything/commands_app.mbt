///|
/// W210 / CS-198 / ADR-0020：`app replay <unit>` —— 会话级回放。
/// 读取 `<unit>/session.json` 与会话录制，按 `entries` 顺序逐入口顺序回放（DR-33），
/// 合并 observed 并逐行写 `entry`（DR-34），原子写 `--out`，再以同源 `evaluate` 得出裁决
/// （不得自造 pass）。`app record` 仍为保留子命令。
async fn cmd_app_replay(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  if parsed.has_flag("observed") {
    die(2, "app replay 不接受 --observed（仅 app record 接受）")
  }
  let ctx = unit_context(parsed)
  let unit = ctx.unit
  let dir = ctx.dir
  let fs = ctx.fs
  let out_path = @model.app_replay_output_path(dir, parsed.flag("out")) catch {
    err => die_engine(err)
  }
  let timeout_ms = @model.resolve_timeout(parsed.flag("timeout")) catch {
    err => die_engine(err)
  }
  let session = @model.load_session_manifest(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let recording_path = dir + "/recording.jsonl"
  let recording_text = fs.read(recording_path) catch { err => die_engine(err) }
  let recording_lines = @model.split_text_lines(recording_text)
  let inputs = @model.session_replay_inputs(recording_text, session) catch {
    err => die_engine_recording(err, recording_path)
  }
  let header_line = recording_lines[0]
  let parts : Array[(String, Array[String])] = []
  let entry_rows : Array[(String, String, String, Int32)] = []
  let replay_started = @async.now()
  progress_begin("replay")
  for item in inputs {
    let name = item.0
    let path = item.1
    let sub_text = item.2
    let observed = @harness.replay_to_observed_native(
      sub_text,
      path,
      timeout_ms,
      roots=path_roots,
    ) catch {
      err => die_engine_recording(err, recording_path)
    }
    let actions : Array[String] = []
    let mut index = 1
    while index < observed.length() {
      actions.push(observed[index])
      index = index + 1
    }
    let kind = match @model.session_entry(session, name) {
      Some(entry) => entry.kind()
      None => ""
    }
    entry_rows.push((name, kind, path, actions.length()))
    parts.push((name, actions))
  }
  progress_end("replay", replay_started)
  let merged = @model.session_merge_observed(header_line, parts, session) catch {
    err => die_engine_recording(err, recording_path)
  }
  @harness.write_replay_output(out_path, merged) catch {
    err => die_engine(err)
  }
  let observed_lines = @model.split_text_lines(merged)
  let moon_version = resolve_moon_version_now()
  let evaluation = @model.evaluate(
    recording_lines,
    observed_lines,
    [],
    0,
    true,
    true,
    moon_version~,
    mbt_any_version=@model.mbt_any_version(),
    roots=path_roots,
  ) catch {
    err => die_engine(err)
  }
  let verdict = evaluation.verdict()
  let counts = evaluation.counts()
  let not_proven = evaluation.not_proven()
  if parsed.has_flag("json") {
    println(
      @model.app_replay_report_json(
        unit~,
        target=session.target(),
        verdict~,
        counts~,
        entries=entry_rows,
        observed=out_path,
        not_proven~,
      ).stringify(indent=2),
    )
  } else {
    println(
      @model.app_replay_summary_line(
        unit~,
        target=session.target(),
        verdict~,
        entries=inputs.length(),
        cases=counts.cases(),
      ),
    )
    for row in entry_rows {
      println(@model.app_replay_entry_line(name=row.0, kind=row.1, cases=row.3))
    }
    for line in not_proven {
      println("not_proven: " + line)
    }
  }
  exit_with(if verdict.to_string() == "pass" { 0 } else { 1 })
}

///|
/// W217 / CS-205 / CS-206：`app` 命令分发（`record` / `replay`）。
async fn cmd_app(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  match parsed.subcommand() {
    "record" => cmd_app_record(parsed, path_roots)
    _ => cmd_app_replay(parsed, path_roots)
  }
}

///|
/// W217 / CS-205 / CS-206：`app record <unit> --observed <observed.jsonl>` —— 会话观测 → 会话录制。
/// 先校验 session@1（录制 header unit/target 与动作 entry 归属），再复用 `record_from_observed`
/// 保留动作 `entry` 字段生成 recording.jsonl + manifest.json，并写 contract.json。
async fn cmd_app_record(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
  let ctx = unit_context(parsed)
  let unit = ctx.unit
  let dir = ctx.dir
  let fs = ctx.fs
  if parsed.has_flag("out") || parsed.has_flag("timeout") {
    die(2, "app record 不支持 --out/--timeout（仅 app replay 接受）")
  }
  let observed_path = match parsed.flag("observed") {
    Some(path) => path
    None => die(2, "app record 需要 --observed <observed.jsonl>")
  }
  let session = @model.load_session_manifest(fs, dir, unit) catch {
    err => die_engine(err)
  }
  let observed_text = fs.read(observed_path) catch { err => die_engine(err) }
  let _ = @model.session_validate_recording(observed_text, session) catch {
    err => die_engine(err)
  }
  let observed_lines = @model.split_text_lines(observed_text)
  if observed_lines.length() == 0 {
    die_engine(
      @model.error_with_file(
        @model.error_invalid_format("observed", "观测文件为空"),
        observed_path,
      ),
    )
  }
  let observed_header = @model.parse_header(observed_lines[0]) catch {
    err => die_engine_recording(err, observed_path)
  }
  let target_for_record = observed_header.target()
  note_error_target(target_for_record)
  let existing_manifest : @model.Manifest? = if fs.exists(
      dir + "/" + @model.manifest_file(),
    ) {
    Some(load_manifest_checked(fs, dir, unit) catch { err => die_engine(err) })
  } else {
    None
  }
  let existing_targets : Array[String]? = match existing_manifest {
    Some(m) => Some(m.targets())
    None => None
  }
  let existing_recordings : Map[String, String]? = match existing_manifest {
    Some(m) => {
      let map : Map[String, String] = Map([])
      for t in m.targets() {
        match m.recording_for(t) {
          Some(name) => map[t] = name
          None => ()
        }
      }
      Some(map)
    }
    None => None
  }
  let entry_path = session.entries()[0].path()
  let moon_version = resolve_moon_version_now()
  let nondeterministic = match existing_manifest {
    Some(m) => m.nondeterministic()
    None => []
  }
  let created_at : String? = match existing_manifest {
    Some(m) => m.created_at()
    None => None
  }
  let files = @model.record_from_observed(
    observed_text,
    unit~,
    entry_path~,
    watch_files=session.watch_files(),
    moon_version~,
    clock=session.clock(),
    created_at?,
    nondeterministic~,
    existing_targets?,
    existing_recordings?,
    roots=path_roots,
  ) catch {
    err => die_engine(err)
  }
  let record_manifest = @model.parse_manifest(files.manifest_text(), unit) catch {
    err => die_engine(err)
  }
  let recording_filename = match
    record_manifest.recording_for(target_for_record) {
    Some(name) => name
    None => "recording.jsonl"
  }
  let recording_path = dir + "/" + recording_filename
  let manifest_path = dir + "/manifest.json"
  let contract_path = dir + "/contract.json"
  let signed : Array[(String, String)] = []
  let seen_recording : Array[String] = []
  for t in record_manifest.targets() {
    match record_manifest.recording_for(t) {
      Some(name) =>
        if !seen_recording.contains(name) {
          seen_recording.push(name)
          let content = if name == recording_filename {
            files.recording_text()
          } else {
            fs.read(dir + "/" + name) catch {
              err => die_engine(err)
            }
          }
          signed.push((name, content))
        }
      None => ()
    }
  }
  signed.push((@model.manifest_file(), files.manifest_text()))
  let kd_path = dir + "/" + @model.known_diffs_file()
  if fs.exists(kd_path) {
    let kd = fs.read(kd_path) catch { err => die_engine(err) }
    signed.push((@model.known_diffs_file(), kd))
  }
  for name in @model.fuzz_evidence_files(fs, dir, record_manifest.targets()) {
    let content = fs.read(dir + "/" + name) catch { err => die_engine(err) }
    signed.push((name, content))
  }
  @model.write_text_file(recording_path, files.recording_text()) catch {
    err => die_io("无法写入 " + recording_path + ": " + err.message())
  }
  @model.write_text_file(manifest_path, files.manifest_text()) catch {
    err => die_io("无法写入 " + manifest_path + ": " + err.message())
  }
  @model.write_text_file(contract_path, @model.contract_text(unit, signed)) catch {
    err => die_io("无法写入 " + contract_path + ": " + err.message())
  }
  let record_lines = @model.split_text_lines(files.recording_text())
  let record_actions = if record_lines.length() > 0 {
    record_lines.length() - 1
  } else {
    0
  }
  if parsed.has_flag("json") {
    println(
      @model.app_record_report_json(
        unit~,
        target=target_for_record,
        actions=record_actions,
        recording=recording_path,
        manifest=manifest_path,
        contract=contract_path,
      ).stringify(indent=2),
    )
  } else {
    println(
      @model.app_record_summary_line(
        unit~,
        target=target_for_record,
        actions=record_actions,
        recording=recording_path,
      ),
    )
  }
  exit_with(0)
}
