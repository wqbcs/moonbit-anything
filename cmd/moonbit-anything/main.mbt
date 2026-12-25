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
/// 打印错误并以指定退出码终止（ER-09：人读错误写 stderr；返回泛型以满足 catch 分支的类型要求）
fn[T] die(code : Int32, message : String) -> T {
  eprint_line("moonbit-anything: " + message)
  exit_with(code)
  panic()
}

///|
/// 打印裁决摘要（人读模式）：首行必须是未证明内容（VR-15）
fn print_human(unit : String, evaluation : @model.Evaluation) -> Unit {
  let not_proven = evaluation.not_proven()
  println(@model.human_not_proven_line(not_proven))
  let counts = evaluation.counts()
  println(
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
      let value = @string.parse_int(raw) catch { _ => 3 }
      if value > 0 {
        value
      } else {
        3
      }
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
    err => die(err.exit_code(), err.message())
  }
  let command = parsed.command().to_string()
  if command == "info" {
    let moon_version = resolve_moon_version_now()
    let node_version = probe_node_version()
    if parsed.has_flag("json") {
      let info : Map[String, Json] = Map([])
      info["moon"] = Json::string(moon_version)
      info["mbt_any"] = Json::string("0.0.1")
      info["node"] = Json::string(node_version)
      info["targets_supported"] = Json::array([
        Json::string("js"),
        Json::string("native"),
      ])
      info["manifest"] = null
      println(Json::object(info).stringify(indent=2))
    } else {
      println(
        "moonbit-anything 0.0.1 (moon " +
        moon_version +
        ", " +
        current_target() +
        "; node " +
        node_version +
        ")",
      )
    }
    exit_with(0)
  }
  if command == "selftest" {
    let results = @model.run_all() catch { _ => [] }
    let mut failed = 0
    for result in results {
      println(result.tactic().id() + ": " + result.status().to_string())
      if result.status().to_string() != "rejected" {
        failed = failed + 1
      }
    }
    exit_with(if failed == 0 { 0 } else { 1 })
  }
  if command == "diff" || command == "gate" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    let accepted = match parsed.flag("accept-known-diffs") {
      Some(raw) => @string.parse_int(raw) catch { _ => 0 }
      None => 0
    }
    // IP-06：--replay <entry> 用 MoonBit 内建回放器生成本次 observed（不写盘）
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
        let recording_text = @model.default_filesystem().read(
          dir + "/recording.jsonl",
        ) catch {
          err => die(err.exit_code(), err.message())
        }
        Some(
          replay_to_observed_native(recording_text, entry, timeout_ms) catch {
            err => die(err.exit_code(), err.message())
          },
        )
      }
      None => None
    }
    let moon_version = resolve_moon_version_now()
    let base_fs = @model.default_filesystem()
    let fs = match observed_override {
      Some(lines) =>
        base_fs.with_override(dir + "/observed.jsonl", lines.join("\n") + "\n")
      None => base_fs
    }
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
      strict=parsed.has_flag("strict"),
    ) catch {
      err =>
        die(
          if err.exit_code() == 0 {
            3
          } else {
            err.exit_code()
          },
          err.message(),
        )
    }
    let max_report = @model.resolve_max_report(parsed.flag("max-report")) catch {
      err => die(err.exit_code(), err.message())
    }
    let report_json = @model.limit_report_diffs(evaluation.report(), max_report)
    if parsed.has_flag("json") {
      println(report_json.stringify(indent=2))
    } else {
      print_human(unit, evaluation)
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
          err => die(3, "无法写入 " + path + ": " + err.message())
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
          err => die(3, "无法写入 " + path + ": " + err.message())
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
          err => die(3, "无法写入 " + path + ": " + err.message())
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
          err => die(3, "无法写入 " + path + ": " + err.message())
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
          err => die(3, "无法写入 " + path + ": " + err.message())
        }
      }
      None => ()
    }
    exit_with(exit_code_for(evaluation.verdict()))
  }
  if command == "record" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    let observed_path = match parsed.flag("observed") {
      Some(path) => path
      None => die(2, "record 需要 --observed <observed.jsonl>")
    }
    let entry_path = match parsed.flag("entry") {
      Some(path) => path
      None => die(2, "record 需要 --entry <port.js>")
    }
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    let fs = @model.default_filesystem()
    let observed_text = fs.read(observed_path) catch {
      err => die(err.exit_code(), err.message())
    }
    let watches : Array[String] = []
    let moon_version = resolve_moon_version_now()
    let files = @model.record_from_observed(
      observed_text,
      unit~,
      entry_path~,
      watch_files=watches,
      moon_version~,
    ) catch {
      err => die(err.exit_code(), err.message())
    }
    let recording_path = dir + "/recording.jsonl"
    let manifest_path = dir + "/manifest.json"
    @model.write_text_file(recording_path, files.recording_text()) catch {
      err => die(3, "无法写入 " + recording_path + ": " + err.message())
    }
    @model.write_text_file(manifest_path, files.manifest_text()) catch {
      err => die(3, "无法写入 " + manifest_path + ": " + err.message())
    }
    println("record: wrote " + recording_path + " and " + manifest_path)
    exit_with(0)
  }
  if command == "coverage" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    let fs = @model.default_filesystem()
    let recording_text = fs.read(dir + "/recording.jsonl") catch {
      err => die(err.exit_code(), err.message())
    }
    let lines = @model.split_text_lines(recording_text)
    let coverage = @model.summarize_coverage(lines, false) catch {
      err => die(err.exit_code(), err.message())
    }
    let json = @model.coverage_json(coverage, @model.FuzzSummary::none())
    if parsed.has_flag("json") {
      println(json.stringify(indent=2))
    } else {
      println("error_branches=" + coverage.error_total().to_string())
      println(
        "stdin=" + (if coverage.has_stdin() { "covered" } else { "uncovered" }),
      )
      println(
        "files=" +
        (if coverage.checks_files() { "checked" } else { "unchecked" }),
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
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    let accepted = match parsed.flag("accept-known-diffs") {
      Some(raw) => @string.parse_int(raw) catch { _ => 0 }
      None => 0
    }
    let moon_version = resolve_moon_version_now()
    let evaluation = @model.run_unit(
      @model.default_filesystem(),
      dir,
      unit,
      true,
      true,
      moon_version~,
      mbt_any_version="0.0.1",
      accepted_count=accepted,
      allow_fallback=parsed.has_flag("allow-fallback"),
    ) catch {
      err =>
        die(
          if err.exit_code() == 0 {
            3
          } else {
            err.exit_code()
          },
          err.message(),
        )
    }
    if parsed.has_flag("json") {
      println(evaluation.report().stringify(indent=2))
    } else {
      for line in evaluation.not_proven() {
        println(line)
      }
      println("verdict=" + evaluation.verdict().to_string())
    }
    exit_with(exit_code_for(evaluation.verdict()))
  }
  if command == "bridge" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    let out = match parsed.flag("out") {
      Some(custom) => custom
      None => "moonbit-anything/port"
    }
    let fs = @model.default_filesystem()
    // IR 来源优先级：--ir <文件> > --entry <源文件>（MoonBit 内建提取，ADR-0010/IP-07）> 录制生成
    let ir_text_opt : String? = match parsed.flag("ir") {
      Some(ir_path) =>
        Some(
          fs.read(ir_path) catch {
            err => die(err.exit_code(), err.message())
          },
        )
      None =>
        match parsed.flag("entry") {
          Some(entry_path) => {
            let source = fs.read(entry_path) catch {
              err => die(err.exit_code(), err.message())
            }
            Some(
              @model.extract_ir(
                unit~,
                entry=entry_path,
                source~,
                moon_version=resolve_moon_version_now(),
              ),
            )
          }
          None => None
        }
    }
    let files = match ir_text_opt {
      Some(ir_text) =>
        @model.generate_port_from_ir(ir_text, unit~) catch {
          err => die(err.exit_code(), err.message())
        }
      None => {
        let recording_text = fs.read(dir + "/recording.jsonl") catch {
          err => die(err.exit_code(), err.message())
        }
        let lines = @model.split_text_lines(recording_text)
        @model.generate_port(lines, unit~) catch {
          err => die(err.exit_code(), err.message())
        }
      }
    }
    for file in files {
      let path = out + "/" + file.path()
      if fs.exists(path) && !parsed.has_flag("force") {
        die(2, "目标已存在: " + path + "（用 --force 覆盖）")
      }
      @model.write_text_file(path, file.content()) catch {
        err => die(3, "无法写入 " + path + ": " + err.message())
      }
    }
    match ir_text_opt {
      Some(ir_text) => {
        let report = @model.untyped_report(ir_text) catch { _ => "" }
        if report != "" {
          let report_path = out + "/UNTYPED.md"
          @model.write_text_file(report_path, report) catch {
            err => die(3, "无法写入 " + report_path + ": " + err.message())
          }
          println("bridge: 存在未推断类型，见 " + report_path)
        }
      }
      None => ()
    }
    println(
      "bridge: wrote " + files.length().to_string() + " file(s) -> " + out,
    )
    exit_with(0)
  }
  if command == "fuzz" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    let per_input = fuzz_per_input(parsed)
    let plan_path = match parsed.flag("plan") {
      Some(path) => path
      None => die(2, "fuzz 需要 --plan <输出路径>")
    }
    let fs = @model.default_filesystem()
    let recording_path = dir + "/recording.jsonl"
    let recording_text = fs.read(recording_path) catch {
      err => die(err.exit_code(), err.message())
    }
    let lines = @model.split_text_lines(recording_text)
    let plan = @model.build_fuzz_plan(lines, per_input~) catch {
      err => die(err.exit_code(), err.message())
    }
    @model.write_text_file(plan_path, plan) catch {
      err => die(3, "无法写入 " + plan_path + ": " + err.message())
    }
    println(
      "fuzz: wrote plan -> " +
      plan_path +
      "（执行：node driver/driver.mjs --plan <plan>）",
    )
    exit_with(0)
  }
  if command == "scan" {
    let positionals = parsed.positionals()
    if positionals.length() == 0 {
      die(2, "缺少 unit 名")
    }
    let unit = positionals[0]
    let dir = match parsed.flag("dir") {
      Some(custom) => custom
      None => resolve_root_dir(parsed, unit)
    }
    let fs = @model.default_filesystem()
    let targets : Array[String] = [
      dir + "/recording.jsonl",
      dir + "/observed.jsonl",
      dir + "/known-diffs.jsonl",
    ]
    let mut total = 0
    for path in targets {
      if fs.exists(path) {
        let text = fs.read(path) catch {
          err => die(err.exit_code(), err.message())
        }
        let findings = @model.scan_secrets(text)
        for finding in findings {
          println(path + ": " + finding.rule() + " -> " + finding.sample())
          total = total + 1
        }
      }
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
    let fs = @model.default_filesystem()
    let recording_text = fs.read(recording_path) catch {
      err => die(err.exit_code(), err.message())
    }
    let observed_lines = match parsed.flag("plan") {
      Some(plan_path) => {
        let plan_text = fs.read(plan_path) catch {
          err => die(err.exit_code(), err.message())
        }
        replay_plan_native(recording_text, plan_text, entry, timeout_ms) catch {
          err => die(err.exit_code(), err.message())
        }
      }
      None =>
        replay_to_observed_native(recording_text, entry, timeout_ms) catch {
          err => die(err.exit_code(), err.message())
        }
    }
    write_replay_output(out_path, observed_lines.join("\n") + "\n") catch {
      err => die(err.exit_code(), err.message())
    }
    println(
      "replay: wrote " +
      (observed_lines.length() - 1).to_string() +
      " action(s) -> " +
      out_path,
    )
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
