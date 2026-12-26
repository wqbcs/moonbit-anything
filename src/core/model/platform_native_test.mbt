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
