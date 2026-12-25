///|
/// js 后端的文件系统实现（组件 C11 第二实现）：调用 Node 内置 `fs`。
/// 契约见 docs/03-spec/filesystem-contract.md。
/// 用 `globalThis.process.getBuiltinModule` 取 fs，避免依赖 CJS/ESM 的 require 差异。
#cfg(target="js")
extern "js" fn js_read_raw(path : String) -> String =
  #|(p) => {
  #|  try {
  #|    const fs = globalThis.process.getBuiltinModule("fs");
  #|    return "OK:" + fs.readFileSync(p, "utf8");
  #|  } catch (e) {
  #|    return "ERR:" + String((e && e.message) || e);
  #|  }
  #|}

///|
#cfg(target="js")
extern "js" fn js_exists_raw(path : String) -> Bool =
  #|(p) => {
  #|  try {
  #|    const fs = globalThis.process.getBuiltinModule("fs");
  #|    fs.accessSync(p);
  #|    return true;
  #|  } catch {
  #|    return false;
  #|  }
  #|}

///|
/// js 后端读取：缺失 → Io（FS-03）；空文件 → ""（FS-04）
#cfg(target="js")
pub fn js_read(path : String) -> String raise EngineError {
  let raw = js_read_raw(path)
  if raw.has_prefix("OK:") {
    raw[3:].to_owned()
  } else if raw.has_prefix("ERR:") {
    raise error_io("读取失败: \{path}（\{raw[4:].to_owned()}）")
  } else {
    raise error_io("读取失败: \{path}")
  }
}

///|
#cfg(target="js")
pub fn FileSystem::js() -> FileSystem {
  FileSystem::new(path => js_read(path), path => js_exists_raw(path))
}

///|
#cfg(target="js")
extern "js" fn js_write_raw(path : String, content : String) -> String =
  #|(p, c) => {
  #|  try {
  #|    const fs = globalThis.process.getBuiltinModule("fs");
  #|    fs.writeFileSync(p, c, "utf8");
  #|    return "OK";
  #|  } catch (e) {
  #|    return "ERR:" + String((e && e.message) || e);
  #|  }
  #|}

///|
#cfg(target="js")
pub fn write_text_file(
  path : String,
  content : String,
) -> Unit raise EngineError {
  let raw = js_write_raw(path, content)
  if raw != "OK" {
    raise error_io("写入失败: \{path}（\{raw}）")
  }
}
