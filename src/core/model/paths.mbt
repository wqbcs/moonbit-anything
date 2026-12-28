///|
/// unit 目录解析（cli-surface §1：工作目录 `.mbt-anything/`，可用 `--root` / `MBT_ANY_ROOT` 覆盖）。
/// 规则：`<root>/.mbt-anything/units/<unit>`；root 为空串/纯空白/`.` 时回落到默认（当前目录）。
/// 去掉 root 末尾的 `/` 与 `\`（保留根路径本身）。
pub fn default_unit_dir(root_dir : String?, unit : String) -> String {
  let root = match root_dir {
    Some(value) => {
      let trimmed = value.trim()
      let mut end = trimmed.length()
      while end > 1 && (trimmed[end - 1] == '/' || trimmed[end - 1] == '\\') {
        end = end - 1
      }
      trimmed[:end].to_owned()
    }
    None => ""
  }
  if root.is_empty() || root == "." {
    ".mbt-anything/units/" + unit
  } else if root == "/" {
    "/.mbt-anything/units/" + unit
  } else {
    root + "/.mbt-anything/units/" + unit
  }
}

///|
/// gate 构建/测试的端口包目录（CS-23）：`--port` > `manifest.port`；未声明/空白返回 None。
pub fn resolve_port_dir(flag : String?, manifest_port : String?) -> String? {
  let from_flag : String? = match flag {
    Some(value) => if value.trim().is_empty() { None } else { Some(value) }
    None => None
  }
  match from_flag {
    Some(value) => Some(value)
    None =>
      match manifest_port {
        Some(value) => if value.trim().is_empty() { None } else { Some(value) }
        None => None
      }
  }
}

///|
/// gate 端口构建/测试 target（MF-18 / CS-49）：`manifest.port_target` 优先，缺省沿用评估 target。
pub fn resolve_port_target(
  manifest_port_target : String?,
  eval_target : String,
) -> String {
  match manifest_port_target {
    Some(value) if !value.trim().is_empty() => value.trim().to_owned()
    _ => eval_target
  }
}

///|
/// CS-49：端口构建 target 与评估 target 不同时的诚实披露行；相同返回 None。
pub fn port_target_note(eval_target : String, port_target : String) -> String? {
  if eval_target == port_target {
    None
  } else {
    Some(
      "端口构建/测试：在 target=\{port_target} 上执行（manifest.port_target）；未在裁决 target=\{eval_target} 上构建/测试端口包",
    )
  }
}

///|
/// W164 / CS-169：unit 目录解析的纯函数入口（`--dir` 显式优先；否则 `--root`，
/// 再否则 `env_root`（`MBT_ANY_ROOT`），最后默认 `.mbt-anything/units/<unit>`）。
/// 把环境变量读取留在 CLI 层，本函数只做规则判定，便于 model 层单测。
pub fn resolved_unit_dir(
  parsed : ParsedArgs,
  env_root : String?,
  unit : String,
) -> String {
  match parsed.flag("dir") {
    Some(custom) => custom
    None => {
      let root : String? = match parsed.flag("root") {
        Some(custom) => Some(custom)
        None => env_root
      }
      default_unit_dir(root, unit)
    }
  }
}
