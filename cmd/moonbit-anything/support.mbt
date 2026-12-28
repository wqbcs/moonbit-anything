///|
/// W161 / CS-166：按 target 解析 unit 的录制/观测路径（多命令共用的唯一入口）。
/// 新增命令请直接复用本助手，不要再复制 `match target_opt` 分支。
fn resolve_unit_paths(
  fs : @model.FileSystem,
  dir : String,
  unit : String,
  target_opt : String?,
) -> (String, String) {
  match target_opt {
    Some(t) =>
      @model.target_recording_paths(fs, dir, unit, t) catch {
        err => die_engine(err)
      }
    None => default_recording_paths(fs, dir) catch { err => die_engine(err) }
  }
}
