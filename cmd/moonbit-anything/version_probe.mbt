///|
/// 工具链版本探测（ADR-0012）：只被 info/record/diff/gate/confidence 调用。
/// 探测失败返回空串，由 `@model.resolve_moon_version` 回落为 `unknown`，不阻断主流程。
#cfg(target="native")
async fn probe_moon_version_output() -> String {
  let result = @process.run(
    "moon",
    ["version"],
    stdin=@process.Empty,
    stdout=@process.Collect,
    stderr=@process.Collect,
  ) catch {
    _ => return ""
  }
  if result.exit_code != 0 {
    return ""
  }
  result.stdout_text() catch {
    _ => ""
  }
}

///|
#cfg(target="js")
extern "js" fn js_probe_moon_version_output() -> String =
  #|() => {
  #|  try {
  #|    const cp = globalThis.process.getBuiltinModule("child_process");
  #|    return cp.execFileSync("moon", ["version"], { encoding: "utf8", timeout: 5000 });
  #|  } catch (e) {
  #|    return "";
  #|  }
  #|}

///|
#cfg(target="js")
async fn probe_moon_version_output() -> String {
  @async.sleep(0)
  js_probe_moon_version_output()
}

///|
#cfg(target="native")
async fn probe_node_version_output() -> String {
  let result = @process.run(
    "node",
    ["--version"],
    stdin=@process.Empty,
    stdout=@process.Collect,
    stderr=@process.Collect,
  ) catch {
    _ => return ""
  }
  if result.exit_code != 0 {
    return ""
  }
  result.stdout_text() catch {
    _ => ""
  }
}

///|
#cfg(target="js")
extern "js" fn js_probe_node_version_output() -> String =
  #|() => {
  #|  try {
  #|    const cp = globalThis.process.getBuiltinModule("child_process");
  #|    return cp.execFileSync("node", ["--version"], { encoding: "utf8", timeout: 5000 });
  #|  } catch (e) {
  #|    return "";
  #|  }
  #|}

///|
#cfg(target="js")
async fn probe_node_version_output() -> String {
  @async.sleep(0)
  js_probe_node_version_output()
}

///|
/// 当前 `node` 版本（解析失败为空串）
async fn probe_node_version() -> String {
  @model.parse_node_version(probe_node_version_output())
}

///|
/// 当前构建目标名（用于 `info` 显示，不再硬编码）
#cfg(target="native")
fn current_target() -> String {
  "native"
}

///|
#cfg(target="js")
fn current_target() -> String {
  "js"
}

///|
/// 需要的 moon 版本：`MBT_ANY_MOON_VERSION` 覆盖优先，其次真实探测（ADR-0012）
async fn resolve_moon_version_now() -> String {
  let env_value = @env.get_env_var("MBT_ANY_MOON_VERSION")
  match env_value {
    Some(value) if !value.trim().is_empty() =>
      @model.resolve_moon_version(env_value, "")
    _ => {
      let probed = @model.parse_moon_version(probe_moon_version_output())
      @model.resolve_moon_version(None, probed)
    }
  }
}
