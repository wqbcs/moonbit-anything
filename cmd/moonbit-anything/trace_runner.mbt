///|
/// IP-15：`trace` 子命令的数据采集（native 目录遍历；js 后端报 Toolchain）。
/// 字段顺序：all_files, docs, test_files, traceability_text
struct TraceData(
  Array[String],
  Array[(String, String)],
  Array[(String, String)],
  String,
)

///|
#cfg(target="native")
fn trace_skip_dir(name : String) -> Bool {
  name.has_prefix(".") ||
  name == "_build" ||
  name == "node_modules" ||
  name == "target"
}

///|
#cfg(target="native")
async fn trace_walk(root : String, rel : String, out : Array[String]) -> Unit {
  let dir = if rel.is_empty() { root } else { root + "/" + rel }
  let entries = @fs.readdir(dir, sort=true) catch { _ => [] }
  for name in entries {
    let child_rel = if rel.is_empty() { name } else { rel + "/" + name }
    let full = dir + "/" + name
    if @fs.kind(full, follow_symlink=false) is Directory {
      if !trace_skip_dir(name) {
        trace_walk(root, child_rel, out)
      }
    } else if @fs.kind(full, follow_symlink=false) is Regular {
      out.push(child_rel)
    }
  }
}

///|
#cfg(target="native")
async fn trace_collect(root : String) -> TraceData raise @model.EngineError {
  let root_exists = @fs.exists(root) catch { _ => true }
  if !root_exists {
    raise @model.error_not_found("trace 根目录不存在: " + root)
  }
  let files : Array[String] = []
  trace_walk(root, "", files) catch {
    _ => ()
  }
  let docs : Array[(String, String)] = []
  let tests : Array[(String, String)] = []
  let mut traceability_text = ""
  for rel in files {
    if rel.has_suffix(".md") && rel.has_prefix("docs/") {
      let text = @fs.read_text(root + "/" + rel) catch { _ => "" }
      docs.push((rel, text))
      if rel == "docs/04-process/traceability.md" {
        traceability_text = text
      }
    } else if rel.has_suffix("_test.mbt") {
      let text = @fs.read_text(root + "/" + rel) catch { _ => "" }
      tests.push((rel, text))
    }
  }
  TraceData(files, docs, tests, traceability_text)
}

///|
/// js 后端没有目录遍历能力：`trace` 仅支持 native（与 replay/gate build 同一平台矩阵）。
#cfg(target="js")
async fn trace_collect(_root : String) -> TraceData raise @model.EngineError {
  @async.sleep(0)
  // 不可达分支仅为共享结构体在 js 目标上的构造占位（js 后端始终报 Toolchain）
  let empty_files : Array[String] = []
  let empty_pairs : Array[(String, String)] = []
  if empty_files.length() > 0 {
    return TraceData(empty_files, empty_pairs, empty_pairs, "")
  }
  raise @model.error_toolchain(
    "trace 仅支持 native 后端（需要目录遍历）",
  )
}
