///|
/// W161 / CS-166 + W164 / CS-169：按 target 解析 unit 的录制/观测路径（多命令共用的唯一入口）。
/// 规则实现在 model `unit_recording_paths`；本助手只把 EngineError 转成 CLI 错误退出。
/// 新增命令请直接复用本助手，不要再复制 `match target_opt` 分支。
fn resolve_unit_paths(
  fs : @model.FileSystem,
  dir : String,
  unit : String,
  target_opt : String?,
) -> (String, String) {
  @model.unit_recording_paths(fs, dir, unit, target_opt) catch {
    err => die_engine(err)
  }
}

///|
/// W163 / CS-168 + W164 / CS-169：解析 unit 目录（`--dir` 显式优先，否则 `--root`/MBT_ANY_ROOT/默认）。
/// 规则实现在 model `resolved_unit_dir`；环境变量读取留在 CLI 层。
/// 新命令统一使用本助手，不要再复制 `match parsed.flag("dir")` 分支。
fn resolve_dir_for(parsed : @model.ParsedArgs, unit : String) -> String {
  @model.resolved_unit_dir(parsed, @env.get_env_var("MBT_ANY_ROOT"), unit)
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
/// W170 / CS-175：cmd 命令头上下文（unit / dir / fs / 单 target）。
/// 收敛各 `commands_*.mbt` 重复的 `<unit>` 位置参数解析、错误单元回填、目录与文件系统解析。
struct UnitContext {
  unit : String
  dir : String
  fs : @model.FileSystem
  target : String?
}

///|
/// 解析第一个位置参数为 unit（缺失 → Usage 2），回填 `g_error_mode.unit`，
/// 解析 unit 目录与默认文件系统；不解析 `--target`（需要时再调 `with_target`，
/// 以保留各命令自己的解析/诊断登记顺序）。
fn unit_context(parsed : @model.ParsedArgs) -> UnitContext {
  let positionals = parsed.positionals()
  if positionals.length() == 0 {
    die(2, "缺少 unit 名")
  }
  let unit = positionals[0]
  g_error_mode.unit = unit
  let dir = resolve_dir_for(parsed, unit)
  { unit, dir, fs: @model.default_filesystem(), target: None, }
}

///|
/// W170 / CS-175：解析单 target 选项（js/native；all/wasm-gc/未知 → Usage 2），
/// 回填 `g_error_mode.target`，返回带 target 的上下文副本。
fn UnitContext::with_target(
  self : UnitContext,
  parsed : @model.ParsedArgs,
  command : String,
) -> UnitContext {
  let target = optional_single_target(parsed, command)
  match target {
    Some(t) => g_error_mode.target = t
    None => ()
  }
  { unit: self.unit, dir: self.dir, fs: self.fs, target, }
}
