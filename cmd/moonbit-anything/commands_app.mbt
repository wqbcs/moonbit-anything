///|
/// W210 / CS-198 / ADR-0020：`app replay <unit>` —— 会话级回放。
/// 读取 `<unit>/session.json` 与会话录制，按 `entries` 顺序逐入口顺序回放（DR-33），
/// 合并 observed 并逐行写 `entry`（DR-34），原子写 `--out`，再以同源 `evaluate` 得出裁决
/// （不得自造 pass）。`app record` 仍为保留子命令。
async fn cmd_app(
  parsed : @model.ParsedArgs,
  path_roots : @model.PathRoots,
) -> Unit {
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
