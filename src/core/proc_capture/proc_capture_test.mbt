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
#cfg(target="native")
async test "C4 native run 捕获真实进程输出与启动失败" {
  let ok = @proc_capture.run(
    "moon",
    ["version"],
    inherit_env=true,
    timeout_ms=8000,
  ) catch {
    _ => @proc_capture.CaptureSpawnFailed("raised")
  }
  match ok {
    @proc_capture.CaptureCompleted(proc) => {
      assert_eq(proc.exit_code(), 0)
      assert_true(proc.stdout().text_lossy().contains("moon"))
    }
    _ => assert_true(false)
  }
  let bad = @proc_capture.run(
    "definitely-no-such-program-mbt-any",
    [],
    inherit_env=false,
    timeout_ms=8000,
  ) catch {
    _ => @proc_capture.CaptureSpawnFailed("raised")
  }
  match bad {
    @proc_capture.CaptureSpawnFailed(_) => ()
    _ => assert_true(false)
  }
}
