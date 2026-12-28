///|
/// W164 / CS-169：cmd 层工具/只读类子命令实现（info / selftest / trace / inputs /
/// doctor / scan）。从 `main.mbt` 迁出，命令实现按类别独立成文件；新增命令时
/// 在 `main.mbt` 只保留分发一行（与 `commands_*.mbt` 约定一致，见 extending.md）。

///|
/// `info [<unit>]`：版本/平台/离线/manifest 摘要。
async fn cmd_info(parsed : @model.ParsedArgs) -> Unit {
  let moon_version = resolve_moon_version_now()
  let node_version = probe_node_version()
  let offline = @model.offline_from_env(@env.get_env_var("MBT_ANY_OFFLINE"))
  let positionals = parsed.positionals()
  let unit_opt : String? = if positionals.length() > 0 {
    Some(positionals[0])
  } else {
    None
  }
  // W47 / CS-59：无 unit 时 --dir/--root 无效果，fail-fast（不静默忽略，CS-17 精神）
  if unit_opt is None {
    if parsed.flag("dir") is Some(_) || parsed.flag("root") is Some(_) {
      die(2, "--dir/--root 仅与 info <unit> 同用")
    }
  }
  let manifest_json = match unit_opt {
    None => Json::null()
    Some(unit) => {
      g_error_mode.unit = unit
      let dir = resolve_dir_for(parsed, unit)
      let fs = @model.default_filesystem()
      let manifest = load_manifest_checked(fs, dir, unit) catch {
        err => die_engine(err)
      }
      @model.manifest_summary_of(manifest)
    }
  }
  if parsed.has_flag("json") {
    let info = @model.info_json(
      moon=moon_version,
      mbt_any=@model.mbt_any_version(),
      node=node_version,
      targets_supported=["js", "native"],
      manifest_json~,
      offline~,
    )
    println(info.stringify(indent=2))
  } else {
    println(
      "moonbit-anything " +
      @model.mbt_any_version() +
      " (moon " +
      moon_version +
      ", " +
      current_target() +
      "; node " +
      node_version +
      "; offline=" +
      offline.to_string() +
      ")",
    )
    match unit_opt {
      Some(_) => println("manifest: " + manifest_json.stringify())
      None => ()
    }
  }
  exit_with(0)
}

///|
/// `selftest [--only <tactic>]`：内置反造假自检（16 类）。
fn cmd_selftest(parsed : @model.ParsedArgs) -> Unit {
  let results = match parsed.flag("only") {
    Some(raw) => @model.run_only(raw) catch { err => die_engine(err) }
    None => @model.run_all() catch { err => die_engine(err) }
  }
  if results.length() == 0 {
    die(4, "selftest 未返回任何结果（拒绝空结果假绿）")
  }
  let mut failed = 0
  for result in results {
    if !parsed.has_flag("json") {
      println(result.tactic().id() + ": " + result.status().to_string())
    }
    if result.status().to_string() != "rejected" {
      failed = failed + 1
    }
  }
  if parsed.has_flag("json") {
    println(@model.selftest_report_json(results).stringify(indent=2))
  }
  exit_with(if failed == 0 { 0 } else { 1 })
}

///|
/// `trace [--root <dir>] [--json] [--check]`：traceability 覆盖统计（IP-15）。
async fn cmd_trace(parsed : @model.ParsedArgs) -> Unit {
  let root = match parsed.flag("root") {
    Some(custom) => custom
    None => "."
  }
  let data = trace_collect(root) catch { err => die_engine(err) }
  let json = @model.trace_report_json(
    root~,
    all_files=data.0,
    docs=data.1,
    test_files=data.2,
    traceability_text=data.3,
  )
  if parsed.has_flag("json") {
    println(json.stringify(indent=2))
  } else {
    for line in @model.trace_summary_lines(json) {
      println(line)
    }
  }
  let mut dangling = 0
  match json {
    Object(top) => {
      match top.get("traceability") {
        Some(Object(trace)) =>
          for key in ["dangling_rules", "dangling_test_files"] {
            match trace.get(key) {
              Some(Array(items)) => dangling = dangling + items.length()
              _ => ()
            }
          }
        _ => ()
      }
      match top.get("docs") {
        Some(Object(docs)) =>
          for
            key in [
              "missing_from_index", "missing_status", "index_dangling_links",
            ] {
            match docs.get(key) {
              Some(Array(items)) => dangling = dangling + items.length()
              _ => ()
            }
          }
        _ => ()
      }
    }
    _ => ()
  }
  if parsed.has_flag("check") && dangling > 0 {
    exit_with(1)
  }
  exit_with(0)
}

///|
/// `inputs --seed <seed.jsonl> --unit <unit> --out <input-set.json>`：种子 → input-set@1（IX）。
fn cmd_inputs(parsed : @model.ParsedArgs) -> Unit {
  let inputs_options = @model.resolve_inputs_options(parsed) catch {
    err => die_engine(err)
  }
  let seed_path = inputs_options.seed()
  let unit = inputs_options.unit()
  let out_path = inputs_options.out_path()
  let fs = @model.default_filesystem()
  let seed_text = fs.read(seed_path) catch { err => die_engine(err) }
  let (input_set_text, item_count) = @model.seed_to_input_set(seed_text, unit~) catch {
    err => die_engine_source(err, seed_path)
  }
  @model.write_text_file(out_path, input_set_text + "\n") catch {
    err => die_io("无法写入 " + out_path + ": " + err.message())
  }
  if parsed.has_flag("json") {
    println(
      @model.inputs_report_json(unit~, items=item_count, out=out_path).stringify(
        indent=2,
      ),
    )
  } else {
    println(
      "inputs: wrote " + item_count.to_string() + " item(s) -> " + out_path,
    )
  }
  exit_with(0)
}

///|
/// `doctor [--json]`：环境自检（必需项缺失 → 1）。
async fn cmd_doctor(parsed : @model.ParsedArgs) -> Unit {
  let moon_version = resolve_moon_version_now()
  let node_version = probe_node_version()
  let offline = @model.offline_from_env(@env.get_env_var("MBT_ANY_OFFLINE"))
  let targets : Array[String] = ["js", "native"]
  let env_parts : Array[String] = []
  for
    name in [
      "MBT_ANY_MOON_VERSION", "MBT_ANY_ROOT", "MBT_ANY_OFFLINE", "NO_COLOR",
    ] {
    match @env.get_env_var(name) {
      Some(value) if !value.is_empty() => env_parts.push(name + "=" + value)
      _ => ()
    }
  }
  let env_detail = if env_parts.length() == 0 {
    "none"
  } else {
    env_parts.join("; ")
  }
  let cwd = match @env.current_dir() {
    Some(path) => path
    None => ""
  }
  let checks = @model.doctor_checks(
    moon=moon_version,
    node=node_version,
    targets~,
    offline~,
    env_detail~,
    cwd~,
  )
  if parsed.has_flag("json") {
    println(
      @model.doctor_json(
        moon=moon_version,
        mbt_any=@model.mbt_any_version(),
        node=node_version,
        targets_supported=targets,
        offline~,
        env_detail~,
        cwd~,
      ).stringify(indent=2),
    )
  } else {
    println(
      "doctor: mbt-any " +
      @model.mbt_any_version() +
      " targets=" +
      targets.join(",") +
      " offline=" +
      offline.to_string(),
    )
    for line in @model.doctor_summary_lines(checks) {
      println(line)
    }
  }
  exit_with(if @model.doctor_required_ok(checks) { 0 } else { 1 })
}

///|
/// `scan <unit> [--json]`：扫描录制/观测/端口源中的疑似密钥（命中 → 1）。
async fn cmd_scan(parsed : @model.ParsedArgs) -> Unit {
  let ctx = unit_context(parsed)
  let unit = ctx.unit
  let dir = ctx.dir
  let fs = ctx.fs
  let (scan_rec_path, scan_obs_path) = default_recording_paths(fs, dir) catch {
    _ => (dir + "/recording.jsonl", dir + "/observed.jsonl")
  }
  // W74 / CS-79 + W75 / CS-80：manifest 存在时覆盖多 target 录制与目标级证据
  let manifest_path = dir + "/" + @model.manifest_file()
  let manifest : @model.Manifest? = if fs.exists(manifest_path) {
    Some(
      @model.parse_manifest(fs.read(manifest_path), unit) catch {
        err => die_engine(err)
      },
    )
  } else {
    None
  }
  let targets : Array[String] = @model.scan_unit_paths(dir, manifest)
  for extra in [scan_rec_path, scan_obs_path] {
    if !targets.contains(extra) {
      targets.push(extra)
    }
  }
  // W75 / CS-80：manifest.port 指向的端口源目录（native；js 后端不枚举目录）
  if manifest is Some(m) {
    match m.port() {
      Some(port_dir) =>
        for path in collect_port_scan_files(port_dir) {
          if !targets.contains(path) {
            targets.push(path)
          }
        }
      None => ()
    }
  }
  let mut total = 0
  let scan_findings : Array[@model.ScanFinding] = []
  let scan_json = parsed.has_flag("json")
  for path in targets {
    if fs.exists(path) {
      let text = fs.read(path) catch { err => die_engine(err) }
      let findings = @model.scan_secrets(text)
      for finding in findings {
        if !scan_json {
          println(path + ": " + finding.rule() + " -> " + finding.sample())
        }
        scan_findings.push(
          @model.ScanFinding::new(path, finding.rule(), finding.sample()),
        )
        total = total + 1
      }
    }
  }
  if scan_json {
    println(
      @model.scan_report_json(unit~, findings=scan_findings).stringify(indent=2),
    )
    exit_with(if total == 0 { 0 } else { 1 })
  }
  if total == 0 {
    println("scan: 未发现疑似密钥")
    exit_with(0)
  }
  println("scan: 发现 " + total.to_string() + " 处疑似密钥")
  exit_with(1)
}

///|
/// W188 / CS-194：`setup <unit>` —— 本地初始化：在已存在的目标目录生成最小 manifest 骨架。
/// 不构建、不回放、不给裁决；已有 manifest 且无 `--force` → `Usage` 2。
async fn cmd_setup(parsed : @model.ParsedArgs) -> Unit {
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    die(2, "缺少 unit 名")
  }
  let unit = positionals[0]
  g_error_mode.unit = unit
  let dir = resolve_dir_for(parsed, unit)
  let fs = @model.default_filesystem()
  let entry = match parsed.flag("entry") {
    Some(path) if !path.trim().is_empty() => path
    _ => die(2, "setup 需要 --entry <path>")
  }
  let target = @model.resolve_setup_target(parsed.flag("target")) catch {
    err => die_engine(err)
  }
  let manifest_path = dir + "/" + @model.manifest_file()
  if fs.exists(manifest_path) && !parsed.has_flag("force") {
    die(2, "目标已存在: " + manifest_path + "（用 --force 覆盖）")
  }
  let manifest_text = @model.setup_manifest_text(
    unit~,
    target~,
    entry~,
    moon_version=resolve_moon_version_now(),
  )
  @model.write_text_file(manifest_path, manifest_text + "\n") catch {
    err => die_io("无法写入 " + manifest_path + ": " + err.message())
  }
  let written : Array[String] = [manifest_path]
  if parsed.has_flag("session") {
    let session_path = dir + "/" + @model.session_file()
    if fs.exists(session_path) && !parsed.has_flag("force") {
      die(2, "目标已存在: " + session_path + "（用 --force 覆盖）")
    }
    let session_text = @model.setup_session_text(unit~, target~, entry~)
    @model.write_text_file(session_path, session_text + "\n") catch {
      err => die_io("无法写入 " + session_path + ": " + err.message())
    }
    written.push(session_path)
  }
  if parsed.has_flag("json") {
    println(
      @model.setup_report_json(unit~, dir~, target~, entry~, written~).stringify(
        indent=2,
      ),
    )
  } else {
    println("setup: unit=" + unit + " dir=" + dir + " target=" + target)
    println("wrote: " + manifest_path)
  }
  exit_with(0)
}
