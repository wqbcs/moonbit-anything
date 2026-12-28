///|
/// 工具链版本探测（ADR-0012）：只被 info/record/diff/gate/confidence 调用。
/// 探测失败返回空串，由 `@model.resolve_moon_version` 回落为 `unknown`，不阻断主流程。
#cfg(target="native")
async fn probe_version_output(program : String, args : Array[String]) -> String {
  match
    @proc_capture.run(
      program,
      args,
      inherit_env=true,
      timeout_ms=5000,
      limit_bytes=65536,
    ) {
    @proc_capture.CaptureCompleted(proc) =>
      if proc.exit_code() == 0 {
        proc.stdout().text_lossy()
      } else {
        ""
      }
    _ => ""
  }
}

///|
#cfg(target="native")
async fn probe_moon_version_output() -> String {
  probe_version_output("moon", ["version"])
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
  probe_version_output("node", ["--version"])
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

///|
/// W153 / CS-158：`moon version --all` 原始输出（诊断包 ER-12）。
#cfg(target="native")
async fn probe_moon_version_all_now() -> String {
  probe_version_output("moon", ["version", "--all"])
}

///|
#cfg(target="js")
extern "js" fn js_probe_moon_version_all_now() -> String =
  #|() => {
  #|  try {
  #|    const cp = globalThis.process.getBuiltinModule("child_process");
  #|    return cp.execFileSync("moon", ["version", "--all"], { encoding: "utf8", timeout: 5000 });
  #|  } catch (e) {
  #|    return "";
  #|  }
  #|}

///|
#cfg(target="js")
async fn probe_moon_version_all_now() -> String {
  @async.sleep(0)
  js_probe_moon_version_all_now()
}

///|
/// W153 / CS-158：平台 OS/arch（诊断包 ER-12）；探测失败回落 "unknown"。
#cfg(target="native")
async fn probe_platform_os_now() -> String {
  if platform_is_windows() {
    "windows"
  } else {
    let value = probe_version_output("uname", ["-s"]).trim()
    if value.is_empty() {
      "unknown"
    } else {
      value.to_owned()
    }
  }
}

///|
#cfg(target="js")
extern "js" fn js_probe_platform_os_now() -> String =
  #|() => (globalThis.process && globalThis.process.platform) ? String(globalThis.process.platform) : "unknown"

///|
#cfg(target="js")
async fn probe_platform_os_now() -> String {
  @async.sleep(0)
  js_probe_platform_os_now()
}

///|
#cfg(target="native")
async fn probe_platform_arch_now() -> String {
  if platform_is_windows() {
    match @env.get_env_var("PROCESSOR_ARCHITECTURE") {
      Some(value) if !value.trim().is_empty() => value.trim().to_owned()
      _ => "unknown"
    }
  } else {
    let value = probe_version_output("uname", ["-m"]).trim()
    if value.is_empty() {
      "unknown"
    } else {
      value.to_owned()
    }
  }
}

///|
#cfg(target="js")
extern "js" fn js_probe_platform_arch_now() -> String =
  #|() => (globalThis.process && globalThis.process.arch) ? String(globalThis.process.arch) : "unknown"

///|
#cfg(target="js")
async fn probe_platform_arch_now() -> String {
  @async.sleep(0)
  js_probe_platform_arch_now()
}
