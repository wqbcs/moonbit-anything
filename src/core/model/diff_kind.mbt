///|
/// 差异类型封闭集（docs/03-spec/verdict-rules.md §2，VR-04）
pub(all) enum DiffKind {
  Stdout
  Stderr
  Exit
  Files
  HttpStatus
  HttpHeader
  HttpBody
  BodyField
  Missing
  Extra
  Error
  ErrorMissing
  SuspectedHardcode
  Timeout
  Build
}

///|
pub fn DiffKind::to_string(self : DiffKind) -> String {
  match self {
    Stdout => "stdout"
    Stderr => "stderr"
    Exit => "exit"
    Files => "files"
    HttpStatus => "http-status"
    HttpHeader => "http-header"
    HttpBody => "http-body"
    BodyField => "body-field"
    Missing => "missing"
    Extra => "extra"
    Error => "error"
    ErrorMissing => "error-missing"
    SuspectedHardcode => "suspected-hardcode"
    Timeout => "timeout"
    Build => "build"
  }
}

///|
/// 解析差异类型；不在封闭集内返回 None（VR-04：实现里不得出现未列出的 kind）
pub fn DiffKind::parse(raw : String) -> DiffKind? {
  match raw {
    "stdout" => Some(Stdout)
    "stderr" => Some(Stderr)
    "exit" => Some(Exit)
    "files" => Some(Files)
    "http-status" => Some(HttpStatus)
    "http-header" => Some(HttpHeader)
    "http-body" => Some(HttpBody)
    "body-field" => Some(BodyField)
    "missing" => Some(Missing)
    "extra" => Some(Extra)
    "error" => Some(Error)
    "error-missing" => Some(ErrorMissing)
    "suspected-hardcode" => Some(SuspectedHardcode)
    "timeout" => Some(Timeout)
    "build" => Some(Build)
    _ => None
  }
}

///|
/// 直接 fail 的 kind 集合（VR-14）
pub fn DiffKind::is_hard_failure(self : DiffKind) -> Bool {
  match self {
    Missing | Extra | Exit | Error | ErrorMissing | Timeout => true
    _ => false
  }
}
