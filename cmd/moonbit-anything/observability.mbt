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
      mbt_any_version=@model.mbt_any_version(),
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
      mbt_any_version=@model.mbt_any_version(),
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
