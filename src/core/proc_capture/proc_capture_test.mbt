///|
test "RF-14 文本流与截断：ASCII 超限记录原始字节数" {
  let info = @proc_capture.captured_stream_info(b"hello", 1024)
  assert_eq(info.truncated_bytes(), 0)
  assert_eq(info.to_json().stringify(), "\"hello\"")
  let cut = @proc_capture.captured_stream_info(b"abcdef", 3)
  assert_eq(cut.truncated_bytes(), 6)
  assert_eq(cut.to_json().stringify(), "\"abc\"")
}

///|
test "RF-14 二进制流走 b64；含 NUL 的文本仍可还原" {
  let bin = @proc_capture.captured_stream_info(b"\xff\xfe\x00", 1024)
  assert_eq(bin.truncated_bytes(), 0)
  assert_eq(bin.to_json().stringify(), "{\"b64\":\"//4A\"}")
  let nul = @proc_capture.captured_stream_info(b"a\x00b", 1024)
  assert_eq(nul.truncated_bytes(), 0)
  match nul.stream() {
    @proc_capture.StreamText(text) => {
      assert_eq(text.length(), 3)
      assert_eq(text.get_char(1), Some('\u{0000}'))
    }
    @proc_capture.StreamBinary(_) => assert_true(false)
  }
}

///|
test "RF-15 截断落在多字节 UTF-8 中间时回退到完整码点" {
  let raw = @utf8.encode("ééé")
  assert_eq(raw.length(), 6)
  let info = @proc_capture.captured_stream_info(raw, 3)
  assert_eq(info.truncated_bytes(), 6)
  assert_eq(info.to_json().stringify(), "\"é\"")
}

///|
/// CORE-016：被测进程换成各平台自带、启动开销极小的程序，
/// 不再依赖 `moon` 启动耗时（高负载下曾超过 30 秒超时造成假红）
#cfg(all(target="native", platform="windows"))
fn probe_capture_command() -> (String, Array[String]) {
  ("cmd", ["/C", "echo moon"])
}

///|
#cfg(all(target="native", not(platform="windows")))
fn probe_capture_command() -> (String, Array[String]) {
  ("sh", ["-c", "echo moon"])
}

///|
/// CORE-016：失败信息要写明捕获变体，区分超时、启动失败与真实断言回归
#cfg(target="native")
fn capture_outcome_detail(outcome : @proc_capture.CaptureOutcome) -> String {
  match outcome {
    @proc_capture.CaptureCompleted(proc) =>
      "completed exit=" +
      proc.exit_code().to_string() +
      " stdout=" +
      proc.stdout().text_lossy()[:80].to_owned() +
      " stderr=" +
      proc.stderr().text_lossy()[:80].to_owned()
    @proc_capture.CaptureTimedOut =>
      "timed out（超时内子进程未结束）"
    @proc_capture.CaptureSpawnFailed(detail) => "spawn failed: " + detail
  }
}

///|
#cfg(target="native")
async test "C4 native run 捕获真实进程输出与启动失败" {
  let (program, args) = probe_capture_command()
  let ok = @proc_capture.run(program, args, inherit_env=true, timeout_ms=60000) catch {
    err => fail("proc_capture.run 抛出异常：\{err}")
  }
  match ok {
    @proc_capture.CaptureCompleted(proc) => {
      assert_eq(proc.exit_code(), 0)
      assert_true(proc.stdout().text_lossy().contains("moon"))
    }
    other =>
      fail(
        "期望捕获到进程输出，实际 \{capture_outcome_detail(other)}",
      )
  }
  let bad = @proc_capture.run(
    "definitely-no-such-program-mbt-any",
    [],
    inherit_env=false,
    timeout_ms=30000,
  ) catch {
    _ => @proc_capture.CaptureSpawnFailed("raised")
  }
  match bad {
    @proc_capture.CaptureSpawnFailed(_) => ()
    other =>
      fail("期望启动失败，实际 \{capture_outcome_detail(other)}")
  }
}

///|
#cfg(target="native")
test "RF-22 / DR-12：minimal_env 只含最小必要变量与显式 extra_env" {
  let env = @proc_capture.minimal_env(extra_env={
    "TZ": "UTC",
    "NODE_ENV": "test",
  })
  let allowed = ["PATH", "SystemRoot", "SYSTEMROOT", "WINDIR", "TZ", "NODE_ENV"]
  for entry in env {
    assert_true(allowed.contains(entry.0))
  }
  assert_eq(env.get("TZ"), Some("UTC"))
  assert_eq(env.get("NODE_ENV"), Some("test"))
  assert_eq(env.get("HOME"), None)
  assert_eq(env.get("USERPROFILE"), None)
}
