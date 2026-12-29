///|
/// W221 / CS-209 / ADR-0009 / ADR-0010：`go` 编排命令（仅 native）——
/// 按 `record →（--bridge 时）bridge → gate` 顺序调用同一 CLI 二进制；
/// 任一步非 0 即停并透传退出码；最终 verdict 只能来自可解析的 gate `report@1`。
async fn cmd_go(parsed : @model.ParsedArgs) -> Unit {
  if current_target() != "native" {
    die_with(
      3, "toolchain", "go 仅 native 后端可用（js 报 Toolchain；见 cli-surface CS-209）",
    )
  }
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    die(2, "缺少 unit 名")
  }
  let unit = positionals[0]
  g_error_mode.unit = unit
  let dir = resolve_dir_for(parsed, unit)
  let entry = match parsed.flag("entry") {
    Some(path) if !path.trim().is_empty() => path
    _ => die(2, "go 需要 --entry <path>")
  }
  let (mode, mode_path) = @model.resolve_go_mode(
    parsed.flag("observed"),
    parsed.flag("inputs"),
  ) catch {
    err => die_engine(err)
  }
  let target_opt = optional_single_target(parsed, "go")
  let json_output = parsed.has_flag("json")
  let root_opt = parsed.flag("root")
  let exe = match @env.args() {
    args if args.length() > 0 => args[0]
    _ => die(3, "go 无法定位当前可执行文件")
  }
  let steps : Array[(String, Int32, String)] = []
  // 1) record
  let record_args = @model.go_record_args(
    unit~,
    dir~,
    entry~,
    mode~,
    mode_path~,
    root?=root_opt,
    watch_files?=parsed.flag("watch-files"),
    nondeterministic?=parsed.flag("nondeterministic"),
    pin_clock?=parsed.flag("pin-clock"),
  )
  if json_output {
    record_args.push("--json")
  }
  match run_self_command(exe, record_args, 600000) {
    SelfError(detail) =>
      die_with(3, "toolchain", "go: 无法执行 record: " + detail)
    SelfRan(code, out, err) =>
      if code != 0 {
        steps.push(("record", code, failure_detail(out, err)))
        finish_go(
          parsed,
          unit,
          target_opt.unwrap_or(""),
          None,
          steps,
          None,
          code,
        )
      } else {
        steps.push(("record", 0, ""))
        if !json_output && out.trim() != "" {
          println(out.trim())
        }
      }
  }
  // 2) optional bridge
  if parsed.has_flag("bridge") {
    let bridge_out = match parsed.flag("bridge-out") {
      Some(path) if !path.trim().is_empty() => path
      _ => "moonbit-anything/port"
    }
    ensure_bridge_out(bridge_out)
    let bridge_args = @model.go_bridge_args(
      unit~,
      dir~,
      out=bridge_out,
      root?=root_opt,
    )
    if json_output {
      bridge_args.push("--json")
    }
    match run_self_command(exe, bridge_args, 600000) {
      SelfError(detail) =>
        die_with(3, "toolchain", "go: 无法执行 bridge: " + detail)
      SelfRan(code, out, err) =>
        if code != 0 {
          steps.push(("bridge", code, failure_detail(out, err)))
          finish_go(
            parsed,
            unit,
            target_opt.unwrap_or(""),
            None,
            steps,
            None,
            code,
          )
        } else {
          steps.push(("bridge", 0, ""))
          if !json_output && out.trim() != "" {
            println(out.trim())
          }
        }
    }
  }
  // 3) gate（恒带 --json，verdict 只能来自可解析的 report@1）
  let gate_args = @model.go_gate_args(
    unit~,
    dir~,
    root?=root_opt,
    target?=target_opt,
    port?=parsed.flag("port"),
    strict=parsed.has_flag("strict"),
    float_tolerance?=parsed.flag("float-tolerance"),
    accept_known_diffs?=parsed.flag("accept-known-diffs"),
  )
  gate_args.push("--json")
  match run_self_command(exe, gate_args, 600000) {
    SelfError(detail) =>
      die_with(3, "toolchain", "go: 无法执行 gate: " + detail)
    SelfRan(code, out, err) => {
      let report = @model.go_gate_report(out) catch { err => die_engine(err) }
      let verdict = match @model.go_report_field_string(report, "verdict") {
        Some(value) => value
        None =>
          die_with(
            4, "invalid-format", "go: gate 报告缺少 verdict（CS-209）",
          )
      }
      let target = match @model.go_report_field_string(report, "target") {
        Some(value) => value
        None =>
          match target_opt {
            Some(value) => value
            None => ""
          }
      }
      let detail = if code == 0 { "" } else { failure_detail(out, err) }
      steps.push(("gate", code, detail))
      finish_go(parsed, unit, target, Some(verdict), steps, Some(report), code)
    }
  }
}

///|
/// W221：失败步骤的 detail（优先 stderr，其次 stdout；截断 400 字符避免报告膨胀）。
fn failure_detail(out : String, err : String) -> String {
  let text = if err.trim() != "" { err.trim() } else { out.trim() }
  text[:400].to_owned()
}

///|
/// W221 / CS-209：输出 `go@1` 或人读摘要，并以指定（首个非零步骤或 gate）退出码退出。
fn finish_go(
  parsed : @model.ParsedArgs,
  unit : String,
  target : String,
  verdict : String?,
  steps : Array[(String, Int32, String)],
  gate : Json?,
  exit_code : Int32,
) -> Unit {
  if parsed.has_flag("json") {
    println(
      @model.go_report_json(unit~, target~, verdict?, steps~, gate?).stringify(
        indent=2,
      ),
    )
  } else {
    for step in steps {
      println("go: " + step.0 + " exit=" + step.1.to_string())
    }
    match verdict {
      Some(value) => println("go: verdict=" + value)
      None => println("go: stopped before gate（无 verdict；CS-209）")
    }
  }
  exit_with(exit_code)
}
