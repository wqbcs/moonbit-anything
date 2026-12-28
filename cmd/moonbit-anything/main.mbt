///|
/// 标准库没有 exit：native 直接调 libc（确认于 S-33 的 FFI 能力）
#cfg(target="native")
extern "C" fn c_exit(code : Int32) -> Unit = "exit"

///|
#cfg(target="js")
extern "js" fn js_exit(code : Int32) -> Unit =
  #|(code) => {
  #|  globalThis.process.exit(code);
  #|}

///|
#cfg(target="native")
fn exit_with(code : Int32) -> Unit {
  c_exit(code)
}

///|
#cfg(target="js")
fn exit_with(code : Int32) -> Unit {
  js_exit(code)
}

///|
/// ER-09：人读错误一律写 stderr。native 直接用 fd 2（Windows `_write` / POSIX `write`）。
#cfg(all(target="native", platform="windows"))
#borrow(buf)
extern "C" fn c_write_fd(fd : Int32, buf : Bytes, len : Int32) -> Int32 = "_write"

///|
#cfg(all(target="native", not(platform="windows")))
#borrow(buf)
extern "C" fn c_write_fd(fd : Int32, buf : Bytes, len : Int32) -> Int32 = "write"

///|
#cfg(target="native")
fn eprint_line(line : String) -> Unit {
  let data = @utf8.encode(line + "\n")
  ignore(c_write_fd(2, data, data.length()))
}

///|
#cfg(target="js")
extern "js" fn js_eprintln(line : String) -> Unit =
  #|(line) => {
  #|  globalThis.process.stderr.write(line + "\n");
  #|}

///|
#cfg(target="js")
fn eprint_line(line : String) -> Unit {
  js_eprintln(line)
}

///|
/// `--json` 错误形态的进程级上下文（ER-07/ER-08/ER-15）：仅在已接受 `--json` 的命令下启用。
struct ErrorMode {
  mut json : Bool
  mut unit : String
  mut target : String
  mut moon : String
}

///|
let g_error_mode : ErrorMode = { json: false, unit: "", target: "", moon: "", }

///|
/// W154 / CS-159：ER-10 进度级别（`-v` / `--verbose`）开关。
/// 进度行只在显式开关且人读模式（非 `--json`）下写 stderr（ER-09 / ER-15）。
struct ProgressMode {
  mut enabled : Bool
}

///|
let g_progress : ProgressMode = { enabled: false, }

///|
fn progress_enabled() -> Bool {
  g_progress.enabled && !g_error_mode.json
}

///|
fn progress_begin(stage : String) -> Unit {
  if progress_enabled() {
    eprint_line("moonbit-anything: 进度[" + stage + "] 开始")
  }
}

///|
fn progress_end(stage : String, started_ms : Int64) -> Unit {
  if progress_enabled() {
    eprint_line(
      "moonbit-anything: 进度[" +
      stage +
      "] 完成 " +
      (@async.now() - started_ms).to_string() +
      "ms",
    )
  }
}

///|
/// W154 / CS-159：模型阶段事件（`compare` / `judge`）的 begin/end 记时与输出。
let g_stage_starts : Map[String, Int64] = Map([])

///|
fn stage_progress_event(stage : String, phase : String) -> Unit {
  if !progress_enabled() {
    return
  }
  if phase == "begin" {
    g_stage_starts[stage] = @async.now()
    progress_begin(stage)
  } else {
    match g_stage_starts.get(stage) {
      Some(started) => progress_end(stage, started)
      None => ()
    }
  }
}

///|
/// W110 / CS-115：ER-15 错误报告的 target 回填——显式 `--target` 优先，
/// 否则采用命令从录制 header / manifest 解析出的 target（空串不覆盖，
/// 规则由 `@model.error_target_merged` 承载）。
fn note_error_target(detected : String) -> Unit {
  g_error_mode.target = @model.error_target_merged(
    g_error_mode.target,
    detected,
  )
}

///|
/// 退出码兵底 → 报告 error.code（没有 EngineError 可用时）
fn error_code_from_exit(code : Int32) -> String {
  match code {
    2 => "usage"
    3 => "toolchain"
    4 => "invalid-format"
    _ => "internal"
  }
}

///|
/// W155 / CS-160：ER-12 错误退出路径的诊断包上下文（`diff`/`gate` 单 target 且 `--diagnose`）。
/// 预取 `moon version --all`/平台/env 存在性，保证同步的 `die_with` 也能落包。
struct DiagnoseMode {
  mut enabled : Bool
  mut written : Bool
  mut unit : String
  mut dir : String
  mut moon : String
  mut moon_version_all : String
  mut os : String
  mut arch : String
  mut env_presence : Array[(String, Bool)]
}

///|
let g_diagnose : DiagnoseMode = {
  enabled: false,
  written: false,
  unit: "",
  dir: "",
  moon: "",
  moon_version_all: "",
  os: "",
  arch: "",
  env_presence: [],
}

///|
/// W155 / CS-160：ER-13 环境变量白名单——只记录 `TZ`/`LANG`/`NODE_ENV` 是否存在（非空为 true）。
fn diagnose_env_presence() -> Array[(String, Bool)] {
  let presence : Array[(String, Bool)] = []
  for name in ["TZ", "LANG", "NODE_ENV"] {
    let present = match @env.get_env_var(name) {
      Some(value) => !value.is_empty()
      None => false
    }
    presence.push((name, present))
  }
  presence
}

///|
/// W159 / CS-164：登记 `--diagnose` 上下文并预取探测值（diff/gate/drift 共用）。
async fn diagnose_begin(unit : String, dir : String) -> Unit {
  g_diagnose.enabled = true
  g_diagnose.written = false
  g_diagnose.unit = unit
  g_diagnose.dir = dir
  g_diagnose.moon = resolve_moon_version_now()
  g_diagnose.moon_version_all = probe_moon_version_all_now()
  g_diagnose.os = probe_platform_os_now()
  g_diagnose.arch = probe_platform_arch_now()
  g_diagnose.env_presence = diagnose_env_presence()
}

///|
/// W159 / CS-164：成功路径写出诊断包（`--diagnose`；调用方提供 manifest 摘要、counts 与 recent_cases）。
fn write_diagnostics_success(
  unit~ : String,
  target~ : String,
  dir~ : String,
  manifest_summary~ : Json?,
  counts~ : @model.Counts,
  recent_cases~ : Array[(String, String)],
) -> Unit {
  let pack = @model.diagnostics_json(
    unit~,
    target~,
    manifest=manifest_summary,
    counts~,
    toolchain=@model.toolchain_json(
      moon_version=g_diagnose.moon,
      mbt_any_version="0.0.1",
    ),
    moon_version_all=g_diagnose.moon_version_all,
    os=g_diagnose.os,
    arch=g_diagnose.arch,
    recent_cases~,
    env_presence=g_diagnose.env_presence,
  )
  let path = dir + "/" + @model.diagnostics_file()
  @model.write_text_file(path, pack.stringify(indent=2)) catch {
    err => die_io("无法写入 " + path + ": " + err.message())
  }
  g_diagnose.written = true
}

///|
/// W160 / CS-165：读取单 target 评估的 observed 文本（供 `--diagnose` 的 recent_cases；尽力而为，失败返回空串）。
fn diagnose_observed_text(
  fs : @model.FileSystem,
  dir : String,
  unit : String,
  target_opt : String?,
) -> String {
  let paths = match target_opt {
    Some(t) =>
      @model.target_recording_paths(fs, dir, unit, t) catch {
        _ => ("", "")
      }
    None => default_recording_paths(fs, dir) catch { _ => ("", "") }
  }
  if paths.1.is_empty() {
    return ""
  }
  fs.read(paths.1) catch {
    _ => ""
  }
}

///|
/// W155 / CS-160：ER-12 错误退出（2/3/4）也尽力写出 `<unit>/diagnostics.json`：
/// counts 全 0、recent_cases 为空（未完成评估）；manifest 尽力读取（缺失/损坏 → null）；
/// 同一 `diagnostics@1` schema 与环境白名单；写盘失败静默（不掩盖原错误/退出码）。
fn write_diagnostics_on_error() -> Unit {
  if !g_diagnose.enabled || g_diagnose.written {
    return
  }
  g_diagnose.written = true
  let fs = @model.default_filesystem()
  let manifest_summary : Json? = Some(
    @model.manifest_summary_of(
      @model.parse_manifest(
        fs.read(g_diagnose.dir + "/" + @model.manifest_file()),
        g_diagnose.unit,
      ),
    ),
  ) catch {
    _ => {
      let none : Json? = None
      none
    }
  }
  let empty_cases : Array[(String, String)] = []
  let pack = @model.diagnostics_json(
    unit=g_diagnose.unit,
    target=g_error_mode.target,
    manifest=manifest_summary,
    counts=@model.Counts::new(0, 0, 0, 0, 0),
    toolchain=@model.toolchain_json(
      moon_version=g_diagnose.moon,
      mbt_any_version="0.0.1",
    ),
    moon_version_all=g_diagnose.moon_version_all,
    os=g_diagnose.os,
    arch=g_diagnose.arch,
    recent_cases=empty_cases,
    env_presence=g_diagnose.env_presence,
  )
  let path = g_diagnose.dir + "/" + @model.diagnostics_file()
  @model.write_text_file(path, pack.stringify(indent=2)) catch {
    _ => ()
  }
}

///|
/// 打印错误并以指定退出码终止（ER-09：人读错误写 stderr；ER-15：`--json` 时只写 stdout 的 report@1 错误对象）
fn[T] die_with(
  code : Int32,
  code_name : String,
  message : String,
  context? : Array[(String, String)],
) -> T {
  write_diagnostics_on_error()
  if g_error_mode.json {
    let report = @model.error_report_json(
      unit=g_error_mode.unit,
      target=g_error_mode.target,
      code=code_name,
      message~,
      context?,
      not_proven=["未执行回放：" + message],
      toolchain=@model.toolchain_json(
        moon_version=g_error_mode.moon,
        mbt_any_version="0.0.1",
      ),
    )
    let report = @model.mark_experimental(
      report,
      experimental_for_report_target(g_error_mode.target),
    )
    println(report.stringify(indent=2))
  } else {
    eprint_line("moonbit-anything: " + message)
  }
  exit_with(code)
  panic()
}

///|
/// 打印错误并以指定退出码终止（ER-09）
fn[T] die(code : Int32, message : String) -> T {
  die_with(code, error_code_from_exit(code), message)
}

///|
/// 写盘失败（Io，退出码 3）
fn[T] die_io(message : String) -> T {
  die_with(3, "io", message)
}

///|
/// W142 / CS-147：ER-08 `context` 组装——`file` 必填，`line` 命中（`Some`）时追加。
fn context_file_line(file : String, line : Int32?) -> Array[(String, String)] {
  match line {
    Some(n) => [("file", file), ("line", n.to_string())]
    None => [("file", file)]
  }
}

///|
/// EngineError → 报告 error.code（ER-02/ER-04 的唯一映射）。
/// W142 / CS-147：`InvalidFormat` 的 loc 唯一对应单元内文件名时自动写 `context.file`
/// （消息含「第 N 行」时一并写 `context.line`）；其余错误不伪造上下文。
fn[T] die_engine(err : @model.EngineError) -> T {
  let code = if err.exit_code() == 0 { 3 } else { err.exit_code() }
  let message = err.message()
  match @model.error_file_from_location(err.location()) {
    Some(file) =>
      die_with(
        code,
        err.code(),
        message,
        context=context_file_line(file, @model.error_line_from_message(message)),
      )
    None => die_with(code, err.code(), message)
  }
}

///|
/// W135 / CS-140：带 `file` 上下文的引擎错误（ER-08）：`contract-mismatch` 写入
/// `context.file`；其余错误保持原 `die_engine` 行为（不伪造上下文）。
fn[T] die_engine_file(err : @model.EngineError, file : String) -> T {
  if err.code() == "contract-mismatch" {
    die_with(4, "contract-mismatch", err.message(), context=[("file", file)])
  } else {
    die_engine(err)
  }
}

///|
/// W141 / CS-146：带 `file`/`line` 上下文的引擎错误（ER-08）。消息里含 `第 N 行`
/// 时写入 `context.file` 与 `context.line`；否则保持原 `die_engine` 行为（不伪造上下文）。
fn[T] die_engine_recording(err : @model.EngineError, file : String) -> T {
  match @model.error_line_from_message(err.message()) {
    Some(line) =>
      die_with(
        if err.exit_code() == 0 {
          3
        } else {
          err.exit_code()
        },
        err.code(),
        err.message(),
        context=context_file_line(file, Some(line)),
      )
    None => die_engine(err)
  }
}

///|
/// W146 / CS-151：用户传入的格式文件（plan / input-set / input-seed）解析错误：
/// 当 `loc` 属于这三类时写 `context.file = file`（消息含「第 N 行」时一并写 `line`）；
/// 否则回退 `die_engine`（不把别的错误误标到这个文件）。
fn[T] die_engine_source(err : @model.EngineError, file : String) -> T {
  match err.location() {
    "plan" | "input-set" | "input-seed" =>
      die_with(
        if err.exit_code() == 0 {
          3
        } else {
          err.exit_code()
        },
        err.code(),
        err.message(),
        context=context_file_line(
          file,
          @model.error_line_from_message(err.message()),
        ),
      )
    _ => die_engine(err)
  }
}

///|
/// W149 / CS-154：`record --observed` 读观测文本的错误带文件/行号（ER-08）：
/// `loc` 为 `observed` 或消息含「第 N 行」时写 `context.file`（有行号时一并写 `line`）；
/// 否则回退 `die_engine`（不误标其它错误）。
fn[T] die_engine_observed(err : @model.EngineError, file : String) -> T {
  let line = @model.error_line_from_message(err.message())
  let has_context = match line {
    Some(_) => true
    None => err.location() == "observed"
  }
  if has_context {
    die_with(
      if err.exit_code() == 0 {
        3
      } else {
        err.exit_code()
      },
      err.code(),
      err.message(),
      context=context_file_line(file, line),
    )
  } else {
    die_engine(err)
  }
}

///|
/// 把一条 not_proven 说明同时写入人读数组与 report@1 JSON 的 `not_proven`。
fn append_evaluation_note(ev : @model.Evaluation, line : String) -> Unit {
  ev.not_proven().push(line)
  match ev.report() {
    Object(map) =>
      match map.get("not_proven") {
        Some(Array(items)) => items.push(Json::string(line))
        _ => ()
      }
    _ => ()
  }
}

///|
/// gate 未声明端口包时的诚实披露（CS-23）：不执行构建/测试，必须在 not_proven 里明示。
fn append_gate_build_gap(ev : @model.Evaluation) -> Unit {
  append_evaluation_note(
    ev, "端口构建/测试：未执行（未声明端口包；--port <dir> 或 manifest.port 可声明）",
  )
}

///|
/// gate 端口构建 target 与评估 target 不同时的诚实披露（CS-49 / MF-18）。
fn append_gate_port_target_note(
  ev : @model.Evaluation,
  eval_target : String,
  port_target : String,
) -> Unit {
  match @model.port_target_note(eval_target, port_target) {
    Some(line) => append_evaluation_note(ev, line)
    None => ()
  }
}

///|
/// gate 缺少 contract.json 时的诚实披露（CT-03）：录制完整性未签名。
fn append_gate_contract_gap(ev : @model.Evaluation) -> Unit {
  append_evaluation_note(
    ev, "录制完整性：未签名（缺少 contract.json；contract --write 可生成）",
  )
}

///|
/// CT-03：gate 校验 contract.json。返回 true = 已签名且校验通过；
/// false = 未签名（不失败，由调用方追加 not_proven 行）；不匹配 → Contract 错误（退出码 4）。
fn gate_verify_contract(
  fs : @model.FileSystem,
  dir : String,
  unit : String,
  manifest : @model.Manifest,
) -> Bool raise @model.EngineError {
  let path = dir + "/contract.json"
  if !fs.exists(path) {
    return false
  }
  let contract_text = fs.read(path)
  let present : Array[(String, String)] = []
  // W53 / CT-05：manifest.json 本身纳入契约保护
  let manifest_path = dir + "/" + @model.manifest_file()
  if fs.exists(manifest_path) {
    present.push((@model.manifest_file(), fs.read(manifest_path)))
  }
  let seen : Array[String] = []
  for t in manifest.targets() {
    match manifest.recording_for(t) {
      Some(name) =>
        if !seen.contains(name) {
          seen.push(name)
          let p = dir + "/" + name
          if fs.exists(p) {
            present.push((name, fs.read(p)))
          }
        }
      None => ()
    }
  }
  let kd = dir + "/" + @model.known_diffs_file()
  if fs.exists(kd) {
    present.push((@model.known_diffs_file(), fs.read(kd)))
  }
  for name in @model.fuzz_evidence_files(fs, dir, manifest.targets()) {
    present.push((name, fs.read(dir + "/" + name)))
  }
  let mismatches = @model.verify_contract(contract_text, unit, present)
  if mismatches.length() > 0 {
    raise @model.error_contract(
      "contract 校验失败（" +
      mismatches.length().to_string() +
      " 项）：" +
      mismatches.join("；") +
      "；若为有意修改请运行 contract --write 或重新 record",
    )
  }
  true
}

///|
/// 读取 recording.jsonl 的 header target（gate 未显式 --target 且声明端口包时用于构建/测试）。
fn recording_header_target(
  fs : @model.FileSystem,
  dir : String,
) -> String raise @model.EngineError {
  let (recording_path, _) = default_recording_paths(fs, dir)
  let text = fs.read(recording_path)
  let lines = @model.split_text_lines(text)
  if lines.length() == 0 {
    raise @model.error_invalid_format(recording_path, "录制不能为空")
  }
  let header = @model.parse_header(lines[0]) catch {
    err => raise @model.error_with_file(err, recording_path)
  }
  header.target()
}

///|
/// gate 构建/测试（IP-19 / CS-23）：未声明端口包 → (true, true, "")，由调用方追加缺口行；
/// 声明后在端口包目录执行 `moon build --target T --release` → `moon test --target T`。
async fn gate_build_test(
  port_dir : String?,
  target : String,
) -> (Bool, Bool, String) {
  match port_dir {
    None => (true, true, "")
    Some(dir) => {
      let timeout_ms = 300000
      let build_args = ["build", "--target", target, "--release"]
      let build_cmd = "moon " + build_args.join(" ")
      let build_started = @async.now()
      progress_begin("build")
      let (build_code, build_text) = match
        run_moon_command(dir, build_args, timeout_ms) {
        MoonRan(code, text) => (code, text)
        MoonError(detail) =>
          die_with(3, "toolchain", detail, context=[("command", build_cmd)])
      }
      progress_end("build", build_started)
      let build_parsed = @model.parse_build_output(build_text)
      if build_code != 0 || !build_parsed.ok() {
        let detail = if build_parsed.first_error() != "" {
          build_parsed.first_error()
        } else {
          "moon build 退出码 " + build_code.to_string()
        }
        return (false, false, detail)
      }
      let test_args = ["test", "--target", target]
      let test_cmd = "moon " + test_args.join(" ")
      let test_started = @async.now()
      progress_begin("test")
      let (test_code, test_text) = match
        run_moon_command(dir, test_args, timeout_ms) {
        MoonRan(code, text) => (code, text)
        MoonError(detail) =>
          die_with(3, "toolchain", detail, context=[("command", test_cmd)])
      }
      progress_end("test", test_started)
      let test_parsed = @model.parse_test_output(test_text)
      if test_code == 0 && test_parsed.ok() {
        (true, true, "")
      } else {
        let detail = if test_parsed.total() == 0 {
          "moon test 未运行任何用例（exit " +
          test_code.to_string() +
          "）"
        } else {
          "moon test: total=" +
          test_parsed.total().to_string() +
          " passed=" +
          test_parsed.passed().to_string() +
          " failed=" +
          test_parsed.failed().to_string()
        }
        (true, false, detail)
      }
    }
  }
}

///|
/// CS-50：从环境变量列表取第一个非空值。
fn env_path_root(names : Array[String]) -> String? {
  for name in names {
    match @env.get_env_var(name) {
      Some(value) if !value.trim().is_empty() => return Some(value)
      _ => ()
    }
  }
  None
}

///|
/// CS-50：路径环境根（VR-01 第 5 步）：home = HOME/USERPROFILE，tmp = TMPDIR/TMP/TEMP，
/// root = 当前工作目录。
fn detect_path_roots() -> @model.PathRoots {
  @model.path_roots_from_env(
    env_path_root(["HOME", "USERPROFILE"]),
    @env.current_dir(),
    env_path_root(["TMPDIR", "TMP", "TEMP"]),
  )
}

///|
/// W44 / CS-56：递归读取端口包源码（native；排除测试文件与构建/缓存目录）。
#cfg(target="native")
async fn collect_mbt_source(dir : String) -> String {
  let out = StringBuilder()
  let entries = @fs.readdir(dir) catch { _ => return "" }
  for name in entries {
    if name == "_build" ||
      name == "target" ||
      name == "node_modules" ||
      name == ".git" {
      continue
    }
    let p = dir + "/" + name
    if @fs.kind(p) is Directory {
      let sub = collect_mbt_source(p)
      if !sub.trim().is_empty() {
        out.write_string(sub)
        out.write_char('\n')
      }
    } else if @fs.kind(p) is Regular {
      if name.has_suffix(".mbt") &&
        !name.has_suffix("_test.mbt") &&
        !name.has_suffix("_wbtest.mbt") {
        let text = @fs.read_text(p) catch { _ => "" }
        if !text.is_empty() {
          out.write_string(text)
          out.write_char('\n')
        }
      }
    }
  }
  out.to_string()
}

///|
/// W75 / CS-80：递归收集端口目录中的非测试源文件（native；跳过构建/缓存目录）。
#cfg(target="native")
async fn scan_port_source_files(dir : String, out : Array[String]) -> Unit {
  let entries = @fs.readdir(dir, sort=true) catch { _ => return }
  for name in entries {
    if name == "_build" ||
      name == "target" ||
      name == "node_modules" ||
      name == ".git" {
      continue
    }
    let p = dir + "/" + name
    if @fs.kind(p) is Directory {
      scan_port_source_files(p, out)
    } else if @fs.kind(p) is Regular {
      let lower = name.to_lower()
      let is_source = lower.has_suffix(".mbt") ||
        lower.has_suffix(".js") ||
        lower.has_suffix(".mjs") ||
        lower.has_suffix(".cjs")
      let is_test = lower.has_suffix("_test.mbt") ||
        lower.has_suffix("_wbtest.mbt")
      if is_source && !is_test {
        out.push(p)
      }
    }
  }
}

///|
/// W75 / CS-80：端口目录源文件收集入口（native）。
#cfg(target="native")
async fn collect_port_scan_files(dir : String) -> Array[String] {
  let out : Array[String] = []
  if @fs.kind(dir) is Directory {
    scan_port_source_files(dir, out)
  }
  out
}

///|
/// W79 / CS-84：js 后端用 Node fs 递归收集端口目录中的非测试源文件（与 native 同规则）。
#cfg(target="js")
extern "js" fn js_scan_port_files_raw(dir : String) -> String =
  #|(dir) => {
  #|  const fs = globalThis.process.getBuiltinModule("fs");
  #|  const path = globalThis.process.getBuiltinModule("path");
  #|  const out = [];
  #|  const walk = (d) => {
  #|    let names;
  #|    try { names = fs.readdirSync(d); } catch { return; }
  #|    names.sort();
  #|    for (const name of names) {
  #|      if (name === "_build" || name === "target" || name === "node_modules" || name === ".git") continue;
  #|      const p = path.join(d, name).split(path.sep).join("/");
  #|      let st;
  #|      try { st = fs.statSync(p); } catch { continue; }
  #|      if (st.isDirectory()) { walk(p); continue; }
  #|      if (!st.isFile()) continue;
  #|      const lower = name.toLowerCase();
  #|      const isSource = lower.endsWith(".mbt") || lower.endsWith(".js") || lower.endsWith(".mjs") || lower.endsWith(".cjs");
  #|      const isTest = lower.endsWith("_test.mbt") || lower.endsWith("_wbtest.mbt");
  #|      if (isSource && !isTest) out.push(p);
  #|    }
  #|  };
  #|  let root;
  #|  try { root = fs.statSync(dir); } catch { return "[]"; }
  #|  if (!root.isDirectory()) return "[]";
  #|  walk(dir);
  #|  return JSON.stringify(out);
  #|}

///|
/// W79 / CS-84：端口目录源文件收集入口（js；解析 JS 返回的路径数组）。
#cfg(target="js")
fn collect_port_scan_files(dir : String) -> Array[String] {
  let out : Array[String] = []
  let parsed = @json.parse(js_scan_port_files_raw(dir).clamped_view()) catch {
    _ => return out
  }
  match parsed {
    Array(items) =>
      for item in items {
        match item {
          String(text) => out.push(text)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
/// W44 / CS-56 / VR-19：`--replay` 指向可读 JS 入口时的端口源码。
fn replay_entry_source(
  replay_entry : String?,
  fs : @model.FileSystem,
) -> String? {
  match replay_entry {
    Some(entry) =>
      if @model.is_js_entry(entry) && fs.exists(entry) {
        let text = fs.read(entry) catch { err => die_engine(err) }
        if !text.trim().is_empty() {
          return Some(text)
        }
      }
    None => ()
  }
  None
}

///|
/// W44 / CS-56 / VR-19：native 定位端口源码：JS 入口优先，否则读取 MoonBit 端口包目录。
#cfg(target="native")
async fn resolve_port_source(
  port_dir : String?,
  replay_entry : String?,
  fs : @model.FileSystem,
) -> String? {
  match replay_entry_source(replay_entry, fs) {
    Some(source) => Some(source)
    None =>
      match port_dir {
        Some(dir) => {
          let source = collect_mbt_source(dir)
          if source.trim().is_empty() {
            None
          } else {
            Some(source)
          }
        }
        None => None
      }
  }
}

///|
/// W44 / CS-56：js 后端只支持 `--replay` JS 入口的源码扫描（不解目录）。
#cfg(target="js")
fn resolve_port_source(
  port_dir : String?,
  replay_entry : String?,
  fs : @model.FileSystem,
) -> String? {
  let _ = port_dir
  replay_entry_source(replay_entry, fs)
}

///|
/// W80 / CS-85：证据类命令的 `--target` 取值（仅 js/native；all/wasm-gc/未知 → Usage 2）。
fn optional_single_target(
  parsed : @model.ParsedArgs,
  command : String,
) -> String? {
  match parsed.flag("target") {
    None => None
    Some(value) =>
      if value == "js" || value == "native" {
        Some(value)
      } else if value == "all" {
        die(
          2,
          command +
          " 不支持 --target all（请按单个 target 各跑一次）",
        )
      } else if value == "wasm-gc" {
        die(
          2, "--target wasm-gc 为 v0.2 实验（PM-02）；v0.1 支持 js/native",
        )
      } else {
        die(2, "未知的 --target: " + value + "（可用: js/native）")
      }
  }
}

///|
/// IP-14：读录制（+ 可选 observed）得到真实覆盖分析；返回 (analysis, unit, target, observed_present)。
/// W80 / CS-85：`target` 存在时按 `target_recording_paths` 读取 `recordings[T]` 与 `observed.<T>.jsonl`。
fn analyze_unit_coverage(
  fs : @model.FileSystem,
  dir : String,
  unit : String,
  roots : @model.PathRoots,
  target? : String,
  strict? : Bool,
) -> (@model.CoverageAnalysis, String, String, Bool) raise @model.EngineError {
  let is_strict = match strict {
    Some(flag) => flag
    None => false
  }
  let (recording_path, observed_path) = match target {
    Some(t) => @model.target_recording_paths(fs, dir, unit, t)
    None => default_recording_paths(fs, dir)
  }
  let recording_text = fs.read(recording_path)
  let lines = @model.split_text_lines(recording_text)
  if lines.length() == 0 {
    raise @model.error_with_file(
      @model.error_invalid_format("recording", "录制不能为空"),
      recording_path,
    )
  }
  let header = @model.parse_header(lines[0]) catch {
    err => raise @model.error_with_file(err, recording_path)
  }
  let mut observed_present = false
  let mut error_diffs : Array[String] = []
  if fs.exists(observed_path) {
    observed_present = true
    let observed_lines = @model.split_text_lines(fs.read(observed_path))
    let diffs = @model.diff_recordings(
      lines,
      observed_lines,
      roots~,
      strict=is_strict,
    )
    error_diffs = @model.error_diff_case_ids(diffs)
  }
  let analysis = @model.analyze_coverage(
    lines,
    false,
    error_diffs,
    observed=observed_present,
  )
  (analysis, header.unit(), header.target(), observed_present)
}

///|
/// IP-14：coverage/confidence 人读摘要（稳定顺序，便于扫读）。
fn print_coverage_human(
  unit : String,
  target : String,
  observed : Bool,
  analysis : @model.CoverageAnalysis,
  fuzz : @model.FuzzSummary,
) -> Unit {
  let cov = analysis.coverage()
  println(
    "unit=" + unit + " target=" + target + " observed=" + observed.to_string(),
  )
  println(
    "error_branches=" +
    analysis.error_covered().to_string() +
    "/" +
    cov.error_total().to_string(),
  )
  println(
    "dimensions=argv:" +
    cov.argv_covered().to_string() +
    "/" +
    cov.actions().to_string() +
    ",stdin:" +
    cov.stdin_covered().to_string() +
    "/" +
    cov.actions().to_string() +
    ",env:" +
    cov.env_covered().to_string() +
    "/" +
    cov.actions().to_string(),
  )
  println(
    "surfaces=files:" +
    (if cov.checks_files() { "checked" } else { "unchecked" }) +
    ",http:" +
    (if cov.checks_http() { "checked" } else { "unchecked" }) +
    ",exit:" +
    (if cov.checks_exit() { "checked" } else { "unchecked" }) +
    ",stdout:" +
    (if cov.checks_stdout() { "checked" } else { "unchecked" }) +
    ",stderr:" +
    (if cov.checks_stderr() { "checked" } else { "unchecked" }),
  )
  println("evidence=" + analysis.evidence().length().to_string())
  if fuzz.ran() {
    println(
      "fuzz=cases:" +
      fuzz.cases().to_string() +
      ",mismatches:" +
      fuzz.mismatches().to_string(),
    )
  } else {
    println("fuzz=not-run")
  }
}

///|
/// 打印裁决摘要（人读模式）：首行必须是未证明内容（VR-15）；`--target` 模式下额外标出 target
fn print_human(
  unit : String,
  evaluation : @model.Evaluation,
  target? : String,
) -> Unit {
  let not_proven = evaluation.not_proven()
  println(@model.human_not_proven_line(not_proven))
  let counts = evaluation.counts()
  let prefix = match target {
    Some(name) => "target=" + name + " "
    None => ""
  }
  println(
    prefix +
    "unit=" +
    unit +
    " verdict=" +
    evaluation.verdict().to_string() +
    " cases=" +
    counts.cases().to_string() +
    " matched=" +
    counts.matched().to_string() +
    " diff=" +
    counts.diff().to_string() +
    " skipped=" +
    counts.skipped().to_string(),
  )
}

///|
/// 退出码映射（docs/03-spec/errors-and-diagnostics.md ER-04）
fn exit_code_for(verdict : @model.Verdict) -> Int32 {
  match verdict.to_string() {
    "pass" => 0
    "fail" => 1
    _ => 4
  }
}

///|
fn fuzz_per_input(parsed : @model.ParsedArgs) -> Int32 {
  match parsed.flag("per-input") {
    Some(raw) => {
      let value : Int32 = @string.parse_int(raw) catch {
        _ => die(2, "--per-input 需要正整数，实际: " + raw)
      }
      if value <= 0 {
        die(2, "--per-input 需要正整数，实际: " + raw)
      }
      value
    }
    None => 3
  }
}

///|
async fn main {
  let raw = @env.args()
  // native: [exe, ...]；js: [node, script, ...]（实测），需按后端丢弃前缀
  let skip = match @model.cli_arg_prefix() {
    count => count
  }
  let argv : Array[String] = []
  let mut index = skip
  while index < raw.length() {
    argv.push(raw[index])
    index = index + 1
  }
  // --help / -h / help：用法写 stdout、退出码 0（CS-18；不受 CS-17 限制）
  if argv.length() > 0 && argv[0] == "help" {
    println(@model.help_text())
    exit_with(0)
  }
  for item in argv {
    if item == "--help" || item == "-h" {
      println(@model.help_text())
      exit_with(0)
    }
  }
  let parsed = @model.parse_args(argv) catch { err => die(2, err.message()) }
  @model.validate_flags(parsed) catch {
    err => die_engine(err)
  }
  let command = parsed.command().to_string()
  g_progress.enabled = parsed.has_flag("verbose")
  let path_roots = detect_path_roots()
  if parsed.has_flag("json") {
    g_error_mode.json = true
    g_error_mode.moon = resolve_moon_version_now()
  }
  if command == "info" {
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
        let dir = match parsed.flag("dir") {
          Some(custom) => custom
          None => resolve_root_dir(parsed, unit)
        }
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
        mbt_any="0.0.1",
        node=node_version,
        targets_supported=["js", "native"],
        manifest_json~,
        offline~,
      )
      println(info.stringify(indent=2))
    } else {
      println(
        "moonbit-anything 0.0.1 (moon " +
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
  if command == "selftest" {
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
  if command == "diff" || command == "gate" {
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
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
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
            let manifest_text = replay_fs.read(
              dir + "/" + @model.manifest_file(),
            ) catch {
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
        let replay_watch_files = @model.manifest_watch_files(
          replay_fs, dir, unit,
        ) catch {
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
      Some(
        load_manifest_checked(fs, dir, unit) catch {
          err => die_engine(err)
        },
      )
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
        None =>
          recording_header_target(fs, dir) catch {
            err => die_engine(err)
          }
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
          mbt_any_version="0.0.1",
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
          for
            line in @model.human_diff_lines(evaluations[i].cases(), max_report) {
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
        None =>
          recording_header_target(fs, dir) catch {
            err => die_engine(err)
          }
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
          mbt_any_version="0.0.1",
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
          mbt_any_version="0.0.1",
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
          append_gate_port_target_note(
            evaluation, eval_target, gate_port_target,
          )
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
      let (trace_rec_path, trace_obs_path) = match single_target {
        Some(t) =>
          @model.target_recording_paths(fs, dir, unit, t) catch {
            err => die_engine(err)
          }
        None =>
          default_recording_paths(fs, dir) catch {
            err => die_engine(err)
          }
      }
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
    let report_target = @model.report_string_field(
      evaluation.report(),
      "target",
    )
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
      let (_, diag_obs_path) = match single_target {
        Some(t) =>
          @model.target_recording_paths(fs, dir, unit, t) catch {
            err => die_engine(err)
          }
        None =>
          default_recording_paths(fs, dir) catch {
            err => die_engine(err)
          }
      }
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
  if command == "record" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let record_started = @async.now()
    progress_begin("record")
    let proxy_mode = parsed.has_flag("http-proxy")
    let inputs_path_opt = parsed.flag("inputs")
    let inputs_mode = inputs_path_opt is Some(_)
    if proxy_mode && inputs_mode {
      die(2, "record 的 --http-proxy 与 --inputs 不能同时使用")
    }
    let entry_path = match parsed.flag("entry") {
      Some(path) => path
      None => die(2, "record 需要 --entry <port.js>")
    }
    let observed_path = match parsed.flag("observed") {
      Some(path) => path
      None =>
        if proxy_mode {
          die(
            2, "record --http-proxy 需要 --observed <observed.jsonl>（捕获输出路径）",
          )
        } else if inputs_mode {
          die(
            2, "record --inputs 需要 --observed <observed.jsonl>（观测输出路径）",
          )
        } else {
          die(2, "record 需要 --observed <observed.jsonl>")
        }
    }
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    let fs = @model.default_filesystem()
    // W46：重录时保留既有 manifest 的 watch_files/port/port_target
    let existing_manifest : @model.Manifest? = if fs.exists(
        dir + "/" + @model.manifest_file(),
      ) {
      Some(
        load_manifest_checked(fs, dir, unit) catch {
          err => die_engine(err)
        },
      )
    } else {
      None
    }
    let watches : Array[String] = match parsed.flag("watch-files") {
      Some(raw) =>
        @model.parse_watch_files(raw) catch {
          err => die_engine(err)
        }
      None =>
        match existing_manifest {
          Some(m) => m.watch_files()
          None => []
        }
    }
    let port : String? = match existing_manifest {
      Some(m) => m.port()
      None => None
    }
    let port_target : String? = match existing_manifest {
      Some(m) => m.port_target()
      None => None
    }
    let created_at : String? = match existing_manifest {
      Some(m) => m.created_at()
      None => None
    }
    // W70 / CS-75：重录时保留既有 manifest 的 bridge 对象
    let bridge : Json? = match existing_manifest {
      Some(m) => m.bridge_json()
      None => None
    }
    // W71 / CS-76：重录时保留既有 manifest 的 input_source 对象
    let input_source : Json? = match existing_manifest {
      Some(m) => m.input_source_json()
      None => None
    }
    let moon_version = resolve_moon_version_now()
    let mut observed_text = ""
    let mut captured = 0
    let clock = match parsed.flag("pin-clock") {
      Some(raw) =>
        @model.validate_pin_clock(raw) catch {
          err => die_engine(err)
        }
      None => "2026-01-01T00:00:00Z"
    }
    // W69 / CS-74：重录时未提供 --nondeterministic 则保留既有 manifest 的声明
    let nondeterministic : Array[String] = match
      parsed.flag("nondeterministic") {
      Some(raw) =>
        @model.parse_nondeterministic_dimensions(raw) catch {
          err => die_engine(err)
        }
      None =>
        match existing_manifest {
          Some(m) => m.nondeterministic()
          None => []
        }
    }
    if proxy_mode {
      let save_cases = parsed.has_flag("save-cases")
      let synthetic = parsed.has_flag("synthetic")
      @model.validate_save_cases(save_cases, synthetic) catch {
        err => die_engine(err)
      }
      let target = @model.resolve_proxy_target(parsed.flag("target")) catch {
        err => die_engine(err)
      }
      note_error_target(target)
      let captures = match http_proxy_capture_native(entry_path, 30000) {
        ProxyCaptureOk(list) => list
        ProxyCaptureError(message) => die_with(3, "toolchain", message)
      }
      if captures.length() == 0 {
        die(
          4, "http-proxy: 未捕获到任何 HTTP 往返（检查 --entry 是否经 HTTP_PROXY 发出请求）",
        )
      }
      captured = captures.length()
      observed_text = @model.proxy_observed_text(
        captures,
        unit~,
        target~,
        save_cases~,
        clock~,
      )
    } else if inputs_mode {
      if parsed.has_flag("save-cases") || parsed.has_flag("synthetic") {
        die(2, "--save-cases/--synthetic 仅与 --http-proxy 同用（RF-20）")
      }
      let target = @model.resolve_proxy_target(parsed.flag("target")) catch {
        err => die_engine(err)
      }
      note_error_target(target)
      let inputs_path = match inputs_path_opt {
        Some(path) => path
        None => die(2, "record --inputs 需要输入集文件")
      }
      let input_set_text = fs.read(inputs_path) catch { err => die_engine(err) }
      let plan_text = @model.input_set_to_plan_text(input_set_text, unit~) catch {
        err => die_engine_source(err, inputs_path)
      }
      // 合成 header（与输入集 unit/target 一致）供内建回放器产出 observed（CS-32）
      let header_map : Map[String, Json] = Map([])
      header_map["t"] = Json::string("header")
      header_map["schema"] = Json::string("moonbit-anything/recording@1")
      header_map["unit"] = Json::string(unit)
      header_map["target"] = Json::string(target)
      header_map["entry"] = Json::object(Map([]))
      let pins : Map[String, Json] = Map([])
      pins["clock"] = Json::string(clock)
      header_map["pins"] = Json::object(pins)
      let header_line = Json::object(header_map).stringify()
      let raw_observed = @harness.replay_plan_native(
        header_line,
        plan_text,
        entry_path,
        30000,
        watch_files=watches,
        roots=path_roots,
      ) catch {
        err => die_engine_source(err, inputs_path)
      }
      // W117 / CS-122：HTTP 计划回放的 observed 行只带 expect，录制前补齐 input
      let plan_is_http = @model.plan_is_http(plan_text) catch { _ => false }
      let observed_lines = if plan_is_http {
        @model.merge_http_plan_inputs(plan_text, raw_observed) catch {
          err => die_engine(err)
        }
      } else {
        raw_observed
      }
      if observed_lines.length() <= 1 {
        die(4, "record --inputs: 未产生任何观测")
      }
      captured = observed_lines.length() - 1
      observed_text = observed_lines.join("\n") + "\n"
    } else {
      if parsed.flag("target") is Some(_) {
        die(
          2, "record --target 仅与 --http-proxy/--inputs 同用（CS-28/CS-32）",
        )
      }
      if parsed.has_flag("save-cases") || parsed.has_flag("synthetic") {
        die(2, "--save-cases/--synthetic 仅与 --http-proxy 同用（RF-20）")
      }
      observed_text = fs.read(observed_path) catch { err => die_engine(err) }
    }
    // W72 / CS-77：从 observed header 取本次录制 target，供多 target manifest 合并命名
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
    let files = @model.record_from_observed(
      observed_text,
      unit~,
      entry_path~,
      watch_files=watches,
      moon_version~,
      clock~,
      created_at?,
      nondeterministic~,
      port?,
      port_target?,
      bridge?,
      input_source?,
      existing_targets?,
      existing_recordings?,
      roots=path_roots,
    ) catch {
      err =>
        if inputs_mode || proxy_mode {
          die_engine(err)
        } else {
          die_engine_observed(err, observed_path)
        }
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
    // W72 / CS-77：契约签所有 target 的录制（先读齐，失败不留半成品）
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
    if proxy_mode || inputs_mode {
      @model.write_text_file(observed_path, observed_text) catch {
        err => die_io("无法写入 " + observed_path + ": " + err.message())
      }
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
    progress_end("record", record_started)
    if parsed.has_flag("json") {
      let record_mode = if proxy_mode {
        "http-proxy"
      } else if inputs_mode {
        "inputs"
      } else {
        "observed"
      }
      let record_lines = @model.split_text_lines(files.recording_text())
      let record_actions = if record_lines.length() > 0 {
        record_lines.length() - 1
      } else {
        0
      }
      println(
        @model.record_report_json(
          unit~,
          target=target_for_record,
          mode=record_mode,
          actions=record_actions,
          recording=recording_path,
          manifest=manifest_path,
          contract=contract_path,
        ).stringify(indent=2),
      )
    } else {
      println(
        if proxy_mode || inputs_mode {
          "record: captured " +
          captured.to_string() +
          " action(s); wrote " +
          observed_path +
          ", " +
          recording_path +
          ", " +
          manifest_path +
          " and " +
          contract_path
        } else {
          "record: wrote " +
          recording_path +
          ", " +
          manifest_path +
          " and " +
          contract_path
        },
      )
    }
    exit_with(0)
  }
  if command == "contract" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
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
  if command == "reduce" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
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
    let (fuzz_rec_path, _) = match target_opt {
      Some(t) =>
        @model.target_recording_paths(fs, dir, unit, t) catch {
          err => die_engine(err)
        }
      None => default_recording_paths(fs, dir) catch { err => die_engine(err) }
    }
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
    let plan_is_stateful = @model.plan_is_stateful(plan_text) catch {
      _ => false
    }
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
  if command == "trace" {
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
  if command == "coverage" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    let fs = @model.default_filesystem()
    let target_opt = optional_single_target(parsed, "coverage")
    match target_opt {
      Some(t) => g_error_mode.target = t
      None => ()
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
  if command == "confidence" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    if parsed.has_flag("diagnose") {
      diagnose_begin(unit, dir)
    }
    let accepted = @model.resolve_accepted_count(
      parsed.flag("accept-known-diffs"),
    ) catch {
      err => die_engine(err)
    }
    let fs = @model.default_filesystem()
    let target_opt = optional_single_target(parsed, "confidence")
    match target_opt {
      Some(t) => g_error_mode.target = t
      None => ()
    }
    let fuzz_target = match target_opt {
      Some(t) => t
      None => recording_header_target(fs, dir) catch { err => die_engine(err) }
    }
    note_error_target(fuzz_target)
    let fuzz_scoped = @model.load_fuzz_summary(
      fs,
      dir,
      unit,
      target=fuzz_target,
    ) catch {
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
      mbt_any_version="0.0.1",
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
    let (conf_rec_path, _) = match target_opt {
      Some(t) =>
        @model.target_recording_paths(fs, dir, unit, t) catch {
          err => die_engine(err)
        }
      None => default_recording_paths(fs, dir) catch { err => die_engine(err) }
    }
    let rec_lines = @model.split_text_lines(
      fs.read(conf_rec_path) catch {
        err => die_engine(err)
      },
    )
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
  if command == "next" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    if parsed.has_flag("diagnose") {
      diagnose_begin(unit, dir)
    }
    let fs = @model.default_filesystem()
    let target_opt = optional_single_target(parsed, "next")
    match target_opt {
      Some(t) => g_error_mode.target = t
      None => ()
    }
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
      mbt_any_version="0.0.1",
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
    let (next_rec_path, _) = match target_opt {
      Some(t) =>
        @model.target_recording_paths(fs, dir, unit, t) catch {
          err => die_engine(err)
        }
      None => default_recording_paths(fs, dir) catch { err => die_engine(err) }
    }
    let recording_text = fs.read(next_rec_path) catch { err => die_engine(err) }
    let recording_kind = @model.recording_kind_of(recording_text) catch {
      err => die_engine_recording(err, next_rec_path)
    }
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
      contract_signed=gate_verify_contract(fs, dir, unit, manifest) catch {
        _ => false
      },
      accepted_known_diffs=next_accepted,
    )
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
      let diag_manifest_json : Json? = Some(
        @model.manifest_summary_of(manifest),
      )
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
  if command == "drift" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    if parsed.has_flag("diagnose") {
      diagnose_begin(unit, dir)
    }
    let original_entry = match parsed.flag("original") {
      Some(path) => path
      None => die(2, "drift 需要 --original <entry>")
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
    // W158 / CS-163：数值比较容差（同 CS-42）
    let float_tolerance = @model.resolve_float_tolerance(
      parsed.flag("float-tolerance"),
    ) catch {
      err => die_engine(err)
    }
    let fs = @model.default_filesystem()
    let target_opt = optional_single_target(parsed, "drift")
    match target_opt {
      Some(t) => g_error_mode.target = t
      None => ()
    }
    let watch_files = @model.manifest_watch_files(fs, dir, unit) catch {
      err => die_engine(err)
    }
    let (drift_rec_path, _) = match target_opt {
      Some(t) =>
        @model.target_recording_paths(fs, dir, unit, t) catch {
          err => die_engine(err)
        }
      None => default_recording_paths(fs, dir) catch { err => die_engine(err) }
    }
    let recording_text = fs.read(drift_rec_path) catch {
      err => die_engine(err)
    }
    let recording_lines = @model.split_text_lines(recording_text)
    if recording_lines.length() == 0 {
      die_engine(@model.error_invalid_format("recording", "录制不能为空"))
    }
    let header = @model.parse_header(recording_lines[0]) catch {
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
      let matched = if cases > drifted_cases {
        cases - drifted_cases
      } else {
        0
      }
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
  if command == "mutate" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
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
    let (mutate_rec_path, mutate_obs_path) = match target_opt {
      Some(t) =>
        @model.target_recording_paths(fs, dir, unit, t) catch {
          err => die_engine(err)
        }
      None => default_recording_paths(fs, dir) catch { err => die_engine(err) }
    }
    let recording_text = fs.read(mutate_rec_path) catch {
      err => die_engine(err)
    }
    let observed_text = fs.read(mutate_obs_path) catch {
      err => die_engine(err)
    }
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
  if command == "inputs" {
    let seed_path = match parsed.flag("seed") {
      Some(path) if !path.trim().is_empty() => path
      _ => die(2, "inputs 需要 --seed <seed.jsonl>")
    }
    let unit = match parsed.flag("unit") {
      Some(value) if !value.trim().is_empty() => value
      _ => die(2, "inputs 需要 --unit <unit>")
    }
    let out_path = match parsed.flag("out") {
      Some(path) if !path.trim().is_empty() => path
      _ => die(2, "inputs 需要 --out <input-set.json>")
    }
    let fs = @model.default_filesystem()
    let seed_text = fs.read(seed_path) catch { err => die_engine(err) }
    let (input_set_text, item_count) = @model.seed_to_input_set(
      seed_text,
      unit~,
    ) catch {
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
  if command == "bridge" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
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
  if command == "fuzz" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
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
    let (fuzz_exec_rec_path, _) = match target_opt {
      Some(t) =>
        @model.target_recording_paths(fs, dir, unit, t) catch {
          err => die_engine(err)
        }
      None => default_recording_paths(fs, dir) catch { err => die_engine(err) }
    }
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
  if command == "bench" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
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
    let (bench_rec_path, _) = match target_opt {
      Some(t) =>
        @model.target_recording_paths(fs, dir, unit, t) catch {
          err => die_engine(err)
        }
      None => default_recording_paths(fs, dir) catch { err => die_engine(err) }
    }
    let recording_text = fs.read(bench_rec_path) catch {
      err => die_engine(err)
    }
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
  if command == "doctor" {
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
          mbt_any="0.0.1",
          node=node_version,
          targets_supported=targets,
          offline~,
          env_detail~,
          cwd~,
        ).stringify(indent=2),
      )
    } else {
      println(
        "doctor: mbt-any 0.0.1 targets=" +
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
  if command == "scan" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    g_error_mode.unit = unit
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    let fs = @model.default_filesystem()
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
        @model.scan_report_json(unit~, findings=scan_findings).stringify(
          indent=2,
        ),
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
  if command == "replay" {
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
    let recording_text = fs.read(recording_path) catch {
      err => die_engine(err)
    }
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
      println(
        @model.replay_report_json(wrote~, out=out_path).stringify(indent=2),
      )
    } else {
      println(
        "replay: wrote " + wrote.to_string() + " action(s) -> " + out_path,
      )
    }
    exit_with(0)
  }
  println("moonbit-anything: 未实现的子命令: " + command)
  exit_with(2)
}

///|
/// 解析 unit 目录：`--dir` 显式覆盖 > `--root` / `MBT_ANY_ROOT` > 默认 `.mbt-anything`
fn resolve_root_dir(parsed : @model.ParsedArgs, unit : String) -> String {
  let root = match parsed.flag("root") {
    Some(custom) => Some(custom)
    None => @env.get_env_var("MBT_ANY_ROOT")
  }
  @model.default_unit_dir(root, unit)
}

///|
/// W48 / MF-12：读入并校验 manifest（含 `bridge.ir` 文件存在性）。
fn load_manifest_checked(
  fs : @model.FileSystem,
  dir : String,
  unit : String,
) -> @model.Manifest raise @model.EngineError {
  let text = fs.read(dir + "/" + @model.manifest_file())
  let manifest = @model.parse_manifest(text, unit)
  @model.validate_bridge_ir(fs, dir, manifest)
  manifest
}

///|
/// W64 / CS-69：取路径所在目录（兼容 `/` 与 `\`；无分隔符 → `.`；根路径返回根）。
fn parent_dir_of(path : String) -> String {
  let mut cut = -1
  match path.rev_find("/") {
    Some(index) => cut = index
    None => ()
  }
  match path.rev_find("\\") {
    Some(index) => if index > cut { cut = index }
    None => ()
  }
  if cut < 0 {
    "."
  } else if cut == 0 {
    path[:1].to_owned()
  } else {
    path[:cut].to_owned()
  }
}

///|
/// W51 / PM-03 / ADR-0015：当前 OS 是否为 Windows（native 编译期；js 运行时读 process.platform）
#cfg(all(target="native", platform="windows"))
fn platform_is_windows() -> Bool {
  true
}

///|
#cfg(all(target="native", not(platform="windows")))
fn platform_is_windows() -> Bool {
  false
}

///|
#cfg(target="js")
extern "js" fn js_platform_is_windows() -> Bool =
  #|() => globalThis.process.platform === "win32"

///|
#cfg(target="js")
fn platform_is_windows() -> Bool {
  js_platform_is_windows()
}

///|
/// W51 / PM-03 / ADR-0015：当前运行 OS × 报告 target 是否为平台矩阵 E 组合
/// （target 未知时回退到工具自身构建目标；当前矩阵 M3：Windows × native）。
fn experimental_for_report_target(target : String) -> Bool {
  let effective = if target.trim().is_empty() {
    current_target()
  } else {
    target
  }
  @model.is_experimental_platform(platform_is_windows(), effective)
}

///|
fn experimental_human_line() -> String {
  "experimental: true（平台矩阵 E：Windows × native；PM-03 / ADR-0015）"
}

///|
/// W56 / MF-15：默认录制/观测路径（无 `--target`）：legacy `recording.jsonl` 优先；
/// 否则若 manifest 存在则走 `default_recording_for`（单 target 回退 recordings[T]；多 target 报 4）。
fn default_recording_paths(
  fs : @model.FileSystem,
  dir : String,
) -> (String, String) raise @model.EngineError {
  let default_rec = dir + "/" + @model.recording_file()
  if fs.exists(default_rec) {
    return (default_rec, dir + "/" + @model.observed_file())
  }
  if fs.exists(dir + "/" + @model.manifest_file()) {
    let manifest_text = fs.read(dir + "/" + @model.manifest_file())
    let manifest = @model.parse_manifest(manifest_text, "")
    let (recording_name, observed_name) = @model.default_recording_for(
      fs, dir, manifest,
    )
    (dir + "/" + recording_name, dir + "/" + observed_name)
  } else {
    (default_rec, dir + "/" + @model.observed_file())
  }
}

///|
/// W148 / CS-153：对每个 watch 基目录做受监视文件快照（成对回放前）。
async fn watch_snapshot_bases(
  bases : Array[String],
  watch_files : Array[String],
) -> Array[(String, Map[String, String])] {
  let snaps : Array[(String, Map[String, String])] = []
  for base in bases {
    snaps.push((base, @harness.watch_snapshot(base, watch_files)))
  }
  snaps
}

///|
/// W148 / CS-153：把每个 watch 基目录恢复到快照状态（成对回放一侧结束后）。
async fn watch_restore_bases(
  watch_files : Array[String],
  snaps : Array[(String, Map[String, String])],
) -> Unit {
  for entry in snaps {
    @harness.watch_restore(entry.0, watch_files, entry.1)
  }
}
