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
