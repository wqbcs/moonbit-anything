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
