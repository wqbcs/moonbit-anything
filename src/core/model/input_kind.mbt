///|
/// W175 / CS-180：输入集（`input-set@1`）/输入种子 kind 封闭集（`argv` / `stateful` / `http`）。
/// 构造子带 `Input` 前缀避免与 `ActionKind`/`RecordingKind` 同名歧义。
pub(all) enum InputKind {
  InputArgv
  InputStateful
  InputHttp
}

///|
pub fn InputKind::to_string(self : InputKind) -> String {
  match self {
    InputArgv => "argv"
    InputStateful => "stateful"
    InputHttp => "http"
  }
}

///|
/// 解析输入集 kind；不在封闭集内返回 None（调用方负责报 InvalidFormat 4）。
pub fn InputKind::parse(raw : String) -> InputKind? {
  match raw {
    "argv" => Some(InputArgv)
    "stateful" => Some(InputStateful)
    "http" => Some(InputHttp)
    _ => None
  }
}
