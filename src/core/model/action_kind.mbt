///|
/// W171 / CS-176：动作种类封闭集（RF-10：`call` / `http` / `ctor` / `method`）。
/// 新增动作种类时：在此加构造子并补 `to_string` / `parse` 分支（编译器会强制所有
/// match 点补齐），再按 extending.md §3 检查单覆盖解析/比较/回放/录制/变异/契约/文档。
pub(all) enum ActionKind {
  Call
  Ctor
  Method
  Http
}

///|
pub fn ActionKind::to_string(self : ActionKind) -> String {
  match self {
    Call => "call"
    Ctor => "ctor"
    Method => "method"
    Http => "http"
  }
}

///|
/// 解析动作种类；不在封闭集内返回 None（调用方负责报 InvalidFormat 4）。
pub fn ActionKind::parse(raw : String) -> ActionKind? {
  match raw {
    "call" => Some(Call)
    "ctor" => Some(Ctor)
    "method" => Some(Method)
    "http" => Some(Http)
    _ => None
  }
}

///|
/// stateful 动作（`ctor` / `method`）——用于录制类型判定与 stateful 回放校验。
pub fn ActionKind::is_stateful(self : ActionKind) -> Bool {
  match self {
    Ctor | Method => true
    Call | Http => false
  }
}
