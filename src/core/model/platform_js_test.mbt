///|
#cfg(target="js")
test "FS-03/04 js 读取真实文件与缺失文件" {
  let fs = @model.FileSystem::js()
  let content = fs.read("examples/hello/recording.jsonl") catch {
    _ => "<error>"
  }
  assert_true(content.contains("\"t\":\"header\""))
  assert_true(fs.exists("examples/hello/recording.jsonl"))
  let status = try {
    let _ = fs.read("examples/definitely-missing.jsonl")
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(status, 3)
}
