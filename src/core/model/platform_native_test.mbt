///|
#cfg(target="native")
test "FS-03/04 native 读写往返与缺失文件错误" {
  let path = "fs_probe_test.tmp"
  @model.native_write(path, "hello\nfile") catch {
    _ => fail("native_write failed")
  }
  assert_true(@model.native_exists(path))
  let content = @model.native_read(path) catch { _ => "<error>" }
  assert_eq(content, "hello\nfile")
  let status = try {
    let _ = @model.native_read("definitely_missing_file.tmp")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 3)
  // W44 / RV-10：write_text_file 先写 .tmp 再 rename，不留临时文件
  let atomic_path = "fs_probe_atomic.tmp"
  @model.write_text_file(atomic_path, "atomic\ncontent") catch {
    _ => fail("write_text_file failed")
  }
  let atomic_content = @model.native_read(atomic_path) catch { _ => "<error>" }
  assert_eq(atomic_content, "atomic\ncontent")
  assert_false(@model.native_exists(atomic_path + ".tmp"))
}

///|
#cfg(target="native")
test "FS-04 空文件返回空串" {
  let path = "fs_probe_empty.tmp"
  @model.native_write(path, "") catch {
    _ => fail("native_write failed")
  }
  let content = @model.native_read(path) catch { _ => "<error>" }
  assert_eq(content, "")
}
