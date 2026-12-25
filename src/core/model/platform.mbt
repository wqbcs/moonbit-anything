///|
/// 极简文件系统抽象（ADR-0009 / 组件 C11 的接口草案）。
/// 只提供读（M1.5 的 CLI 只需要读），写留给后续。
/// 字段顺序：read, exists
pub struct FileSystem((String) -> String raise EngineError, (String) -> Bool)

///|
pub fn FileSystem::new(
  read : (String) -> String raise EngineError,
  exists : (String) -> Bool,
) -> FileSystem {
  FileSystem(read, exists)
}

///|
pub fn FileSystem::read(
  self : FileSystem,
  path : String,
) -> String raise EngineError {
  (self.0)(path)
}

///|
pub fn FileSystem::exists(self : FileSystem, path : String) -> Bool {
  (self.1)(path)
}

///|
/// 内存实现：测试与 CI 用它跑通整条链路，不依赖真实磁盘（R-20 缓解）。
pub fn FileSystem::memory(files : Map[String, String]) -> FileSystem {
  FileSystem::new(
    path => {
      match files.get(path) {
        Some(content) => content
        None => raise error_io("文件不存在: \{path}")
      }
    },
    path => files.get(path) is Some(_),
  )
}

///|
/// 当前后端的默认 FileSystem（native → libc；js → Node fs）
#cfg(target="native")
pub fn default_filesystem() -> FileSystem {
  FileSystem::native()
}

///|
#cfg(target="js")
pub fn default_filesystem() -> FileSystem {
  FileSystem::js()
}

///|
/// `env.args()` 的前缀长度：native 为 1（可执行文件），js 为 2（node + 脚本）
#cfg(target="native")
pub fn cli_arg_prefix() -> Int32 {
  1
}

///|
#cfg(target="js")
pub fn cli_arg_prefix() -> Int32 {
  2
}

///|
/// 叠加一层只读覆盖：路径等于 `path` 时返回 `content`，其余委派给原文件系统（IP-06 回放器用，不写出临时文件）。
pub fn FileSystem::with_override(
  self : FileSystem,
  path : String,
  content : String,
) -> FileSystem {
  FileSystem::new(p => if p == path { content } else { self.read(p) }, p => {
    if p == path {
      true
    } else {
      self.exists(p)
    }
  })
}
