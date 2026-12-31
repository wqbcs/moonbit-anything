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
        mbt_any_version=@model.mbt_any_version(),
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
async fn collect_port_scan_files(dir : String) -> Array[String] {
  @async.sleep(0)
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
  let mut observed_text : String? = None
  if fs.exists(observed_path) {
    observed_present = true
    let observed_raw = fs.read(observed_path)
    observed_text = Some(observed_raw)
    let observed_lines = @model.split_text_lines(observed_raw)
    let diffs = @model.diff_recordings(
      lines,
      observed_lines,
      roots~,
      strict=is_strict,
    ) catch {
      // W241 / CS-150（补）：动作行解析错误（`loc=action`）用录制路径兜底，
      // 观测行错误（`loc=observed`）用观测路径兜底；消息里的「第 N 行」由此映射成 `context.line`。
      err =>
        match err.location() {
          "observed" => raise @model.error_with_default_file(err, observed_path)
          _ => raise @model.error_with_default_file(err, recording_path)
        }
    }
    error_diffs = @model.error_diff_case_ids(diffs)
  }
  // W214 / CS-203：存在 session.json 时校验会话录制/观测（coverage/obligations/prove/confidence/next 共用路径）
  @model.validate_session_if_present(
    fs,
    dir,
    unit,
    recording_text,
    observed_text?,
  )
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
    cmd_info(parsed)
  }
  if command == "selftest" {
    cmd_selftest(parsed)
  }
  if command == "diff" || command == "gate" {
    cmd_diff_gate(parsed, path_roots)
  }
  if command == "record" {
    cmd_record(parsed, path_roots)
  }
  if command == "contract" {
    cmd_contract(parsed)
  }
  if command == "reduce" {
    cmd_reduce(parsed, path_roots)
  }
  if command == "trace" {
    cmd_trace(parsed)
  }
  if command == "coverage" {
    cmd_coverage(parsed, path_roots)
  }
  if command == "obligations" {
    cmd_obligations(parsed, path_roots)
  }
  if command == "prove" {
    cmd_prove(parsed, path_roots)
  }
  if command == "setup" {
    cmd_setup(parsed)
  }
  if command == "confidence" {
    cmd_confidence(parsed, path_roots)
  }
  if command == "next" {
    cmd_next(parsed, path_roots)
  }
  if command == "drift" {
    cmd_drift(parsed, path_roots)
  }
  if command == "mutate" {
    cmd_mutate(parsed, path_roots)
  }
  if command == "inputs" {
    cmd_inputs(parsed)
  }
  if command == "bridge" {
    cmd_bridge(parsed)
  }
  if command == "fuzz" {
    cmd_fuzz(parsed, path_roots)
  }
  if command == "bench" {
    cmd_bench(parsed, path_roots)
  }
  if command == "doctor" {
    cmd_doctor(parsed)
  }
  if command == "scan" {
    cmd_scan(parsed)
  }
  if command == "replay" {
    cmd_replay(parsed, path_roots)
  }
  if command == "app" {
    cmd_app(parsed, path_roots)
  }
  if command == "go" {
    cmd_go(parsed)
  }
  println("moonbit-anything: 未实现的子命令: " + command)
  exit_with(2)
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
/// W56 / MF-15 + W164 / CS-169：默认录制/观测路径（无 `--target`）的 CLI 入口；
/// 规则实现在 model `default_unit_recording_paths`（可直接单测）。
fn default_recording_paths(
  fs : @model.FileSystem,
  dir : String,
) -> (String, String) raise @model.EngineError {
  @model.default_unit_recording_paths(fs, dir)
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
