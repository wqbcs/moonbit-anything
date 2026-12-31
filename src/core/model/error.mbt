///|
/// 统一错误类型（docs/03-spec/errors-and-diagnostics.md ER-01，封闭集）
pub suberror EngineError {
  Usage(String)
  NotFound(String)
  InvalidFormat(String, String)
  Io(String)
  Toolchain(String)
  Internal(String)
  Contract(String)
}

///|
/// 错误 → 退出码（ER-04 为唯一权威表）
pub fn EngineError::exit_code(self : EngineError) -> Int32 {
  match self {
    Usage(_) => 2
    NotFound(_) => 2
    InvalidFormat(_, _) => 4
    Io(_) => 3
    Toolchain(_) => 3
    Internal(_) => 4
    Contract(_) => 4
  }
}

///|
/// 错误 → 报告里的 error.code（ER-02/ER-04）
pub fn EngineError::code(self : EngineError) -> String {
  match self {
    Usage(_) => "usage"
    NotFound(_) => "not-found"
    InvalidFormat(_, _) => "invalid-format"
    Io(_) => "io"
    Toolchain(_) => "toolchain"
    Internal(_) => "internal"
    Contract(_) => "contract-mismatch"
  }
}

///|
/// 人读消息统一前缀（ER-09 / PL-10）
pub fn EngineError::message(self : EngineError) -> String {
  match self {
    Usage(m) => m
    NotFound(m) => m
    InvalidFormat(loc, why) => "\{loc}: \{why}"
    Io(m) => m
    Toolchain(m) => m
    Internal(m) => m
    Contract(m) => m
  }
}

///|
/// 构造器工厂：suberror 的构造在包外不可直接调用，统一由此暴露。
pub fn error_usage(message : String) -> EngineError {
  Usage(message)
}

///|
pub fn error_not_found(message : String) -> EngineError {
  NotFound(message)
}

///|
pub fn error_invalid_format(location : String, reason : String) -> EngineError {
  InvalidFormat(location, reason)
}

///|
pub fn error_io(message : String) -> EngineError {
  Io(message)
}

///|
pub fn error_toolchain(message : String) -> EngineError {
  Toolchain(message)
}

///|
pub fn error_internal(message : String) -> EngineError {
  Internal(message)
}

///|
/// 录制完整性契约不匹配（CT-03；ADR-0013）
pub fn error_contract(message : String) -> EngineError {
  Contract(message)
}

///|
/// W142 / CS-147：`InvalidFormat(loc, why)` 的定位串（`report.mbt` 用其映射 `context.file`）；
/// 其余错误返回空串。
pub fn EngineError::location(self : EngineError) -> String {
  match self {
    InvalidFormat(loc, _) => loc
    _ => ""
  }
}

///|
/// W144 / CS-149：给 `InvalidFormat` 的 `why` 加「第 N 行: 」前缀（其余错误原样返回）。
pub fn error_with_line(err : EngineError, line : Int32) -> EngineError {
  match err {
    InvalidFormat(loc, why) => InvalidFormat(loc, "第 \{line} 行: " + why)
    other => other
  }
}

///|
/// W144 / CS-149：把 `InvalidFormat` 的 `loc` 换成文件路径（其余错误原样返回）。
pub fn error_with_file(err : EngineError, file : String) -> EngineError {
  match err {
    InvalidFormat(_, why) => InvalidFormat(file, why)
    other => other
  }
}

///|
/// W241 / CS-150（补）：`loc` 尚未是文件路径（如 `action`）时用 `file` 兜底，
/// 已含路径分隔符的 `loc`（如 `observed.jsonl` 行错误）原样保留，避免把来源标错文件。
pub fn error_with_default_file(err : EngineError, file : String) -> EngineError {
  match err {
    InvalidFormat(loc, _) =>
      match error_file_from_location(loc) {
        Some(_) => err
        None => error_with_file(err, file)
      }
    other => other
  }
}
