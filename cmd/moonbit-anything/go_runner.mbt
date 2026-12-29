///|
/// W221 / CS-209：`go` 编排的子进程结果（顺序调用同 CLI 二进制，参数数组直传、无 shell）。
enum SelfRun {
  SelfRan(Int32, String, String)
  SelfError(String)
}

///|
/// W221 / CS-209：仅 native 后端实现（js 由 cmd_go 提前报 Toolchain 3；此桩仅为编译）。
#cfg(target="native")
async fn run_self_command(
  program : String,
  args : Array[String],
  timeout_ms : Int32,
) -> SelfRun {
  match @proc_capture.run(program, args, inherit_env=true, timeout_ms~) {
    @proc_capture.CaptureCompleted(proc) =>
      SelfRan(
        proc.exit_code(),
        proc.stdout().text_lossy(),
        proc.stderr().text_lossy(),
      )
    @proc_capture.CaptureTimedOut =>
      SelfError("命令超时（" + timeout_ms.to_string() + "ms）")
    @proc_capture.CaptureSpawnFailed(detail) =>
      SelfError("无法启动：" + detail)
  }
}

///|

///|
/// W221 / CS-209：`--bridge` 输出目录准备（bridge 自身要求 `out/src` 已存在）。
#cfg(target="native")
async fn ensure_bridge_out(out : String) -> Unit {
  @fs.mkdir(out + "/src", recursive=true) catch {
    _ => ()
  }
}

///|
#cfg(target="js")
async fn ensure_bridge_out(out : String) -> Unit {
  @async.sleep(0)
  let _ = out
  ()
}

///|
#cfg(target="js")
async fn run_self_command(
  program : String,
  args : Array[String],
  timeout_ms : Int32,
) -> SelfRun {
  @async.sleep(0)
  let _ = SelfRan(0, "", "")
  SelfError(
    "go 仅 native 后端可用（program=\{program}, args=\{args.length()}, timeout=\{timeout_ms}）",
  )
}
