///|
/// IP-15：仓库自检（`trace` 子命令）的纯函数部分。
/// 统计"文档定义的规则 ID / 测试函数数 / traceability 引用"的实际值，并报告悬空引用。
/// 口径：静态源码统计（不等于某一 target 的运行时测试数）。
fn known_rule_prefixes() -> Array[String] {
  let known : Array[String] = [
    "RF", "MF", "VR", "CS", "ER", "DR", "BG", "IO", "BR", "FS", "PL", "PM", "TS",
    "VC", "HA", "BI", "CT", "RD", "TR", "JS", "IX",
  ]
  known
}

///|
fn is_word_char(ch : Char) -> Bool {
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= 'a' && ch <= 'z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_' ||
  ch == '-'
}

///|
fn is_rule_id(id : String) -> Bool {
  let chars = id.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n && chars[i] >= 'A' && chars[i] <= 'Z' {
    i = i + 1
  }
  if i < 2 || i > 3 {
    return false
  }
  if i >= n || chars[i] != '-' {
    return false
  }
  let prefix = String::from_array(chars[:i])
  if !known_rule_prefixes().contains(prefix) {
    return false
  }
  let mut j = i + 1
  if j >= n || chars[j] < '0' || chars[j] > '9' {
    return false
  }
  while j < n && chars[j] >= '0' && chars[j] <= '9' {
    j = j + 1
  }
  if j < n && chars[j] >= 'a' && chars[j] <= 'z' {
    j = j + 1
  }
  j == n
}

///|
/// 从文本里扫描规则 ID 引用（去重、保留首次出现顺序）。
pub fn trace_scan_ids(text : String) -> Array[String] {
  let chars = text.to_array()
  let n = chars.length()
  let out : Array[String] = []
  let mut i = 0
  while i < n {
    let ch = chars[i]
    if ch >= 'A' && ch <= 'Z' {
      let mut j = i
      while j < n && chars[j] >= 'A' && chars[j] <= 'Z' {
        j = j + 1
      }
      if j < n && chars[j] == '-' && j + 1 < n {
        let mut k = j + 1
        while k < n && chars[k] >= '0' && chars[k] <= '9' {
          k = k + 1
        }
        if k < n && chars[k] >= 'a' && chars[k] <= 'z' {
          k = k + 1
        }
        let start_ok = i == 0 || !is_word_char(chars[i - 1])
        let end_ok = k >= n || !is_word_char(chars[k])
        if start_ok && end_ok && k > j + 1 {
          let id = String::from_array(chars[i:k])
          if is_rule_id(id) && !out.contains(id) {
            out.push(id)
          }
          i = k
          continue
        }
      }
    }
    i = i + 1
  }
  out
}

///|
/// 文档里"定义"的规则 ID：表格行（`| XX-01 | ...`）首格恰为规则 ID。
pub fn trace_defined_ids(docs : Array[(String, String)]) -> Array[String] {
  let out : Array[String] = []
  for doc in docs {
    for raw in doc.1.split("\n") {
      let line = raw.to_owned()
      let trimmed = line.trim().to_owned()
      if trimmed.has_prefix("|") {
        let rest = trimmed[1:].to_owned()
        let first = match rest.split_once("|") {
          Some(pair) => pair.0.to_owned()
          None => rest
        }
        let id = first.trim().to_owned()
        if is_rule_id(id) && !out.contains(id) {
          out.push(id)
        }
      }
    }
  }
  out
}

///|
/// 从 traceability 文本里提取被反引号包住且以 `.mbt` 结尾的测试/源文件引用（去重）。
/// 含 `...` 的通配写法（如 `cmd/.../replay_runner.mbt`）视为通配，跳过。
pub fn trace_mbt_refs(text : String) -> Array[String] {
  let out : Array[String] = []
  let parts = text.split("`").collect()
  let mut i = 1
  while i < parts.length() {
    let token = parts[i].to_owned()
    let trimmed = token.trim().to_owned()
    if trimmed.has_suffix(".mbt") &&
      !trimmed.contains("...") &&
      !trimmed.contains("*") &&
      !trimmed.contains("?") &&
      !out.contains(trimmed) {
      out.push(trimmed)
    }
    i = i + 2
  }
  out
}

///|
/// 统计测试函数数：`_test.mbt` 文件里行首（忽略缩进）`test "` 的次数。
pub fn trace_count_tests(content : String) -> Int32 {
  let mut count = 0
  for raw in content.split("\n") {
    let line = raw.to_owned()
    if line.trim().has_prefix("test \"") {
      count = count + 1
    }
  }
  count
}

///|
fn basename_of(path : String) -> String {
  match path.rev_find("/") {
    Some(index) => path[index + 1:].to_owned()
    None => path
  }
}

///|
/// IP-15：文档清单自检（文档状态/索引勾选脚本化）。
/// 返回 `(total, missing_from_index, missing_status, index_dangling_links)`：
/// - 每个 `docs/**.md`（除 `INDEX.md`）文件名必须出现在 `INDEX.md`；
/// - 每个文档必须有状态行（含 `状态：` 或 `Status:`）；
/// - `INDEX.md` 里的相对 `.md` 链接必须指向存在的文档。
pub fn trace_docs_inventory(
  docs : Array[(String, String)],
) -> (Int32, Array[String], Array[String], Array[String]) {
  let mut index_text = ""
  for doc in docs {
    if doc.0.has_suffix("INDEX.md") {
      index_text = doc.1
    }
  }
  let missing_index : Array[String] = []
  let missing_status : Array[String] = []
  for doc in docs {
    let path = doc.0
    let base = basename_of(path)
    if base != "INDEX.md" && index_text != "" && !index_text.contains(base) {
      missing_index.push(path)
    }
    if !doc.1.contains("状态：") && !doc.1.contains("Status:") {
      missing_status.push(path)
    }
  }
  let dangling_links : Array[String] = []
  if index_text != "" {
    let parts = index_text.split("](").collect()
    let mut i = 1
    while i < parts.length() {
      let rest = parts[i].to_owned()
      match rest.find(")") {
        Some(end) => {
          let raw_link = rest[:end].to_owned()
          let link = match raw_link.find("#") {
            Some(hash) => raw_link[:hash].to_owned()
            None => raw_link
          }
          if link.has_suffix(".md") && !link.has_prefix("http") {
            let target = if link.has_prefix("/") {
              "docs" + link
            } else {
              "docs/" + link
            }
            let mut exists = false
            for doc in docs {
              if doc.0 == target || doc.0 == link {
                exists = true
              }
            }
            if !exists && !dangling_links.contains(link) {
              dangling_links.push(link)
            }
          }
        }
        None => ()
      }
      i = i + 1
    }
  }
  (docs.length(), missing_index, missing_status, dangling_links)
}

///|
/// 生成 `trace@1` 报告（docs/tests/all_files 由 CLI 读入；纯函数便于测试）。
pub fn trace_report_json(
  root~ : String,
  all_files~ : Array[String],
  docs~ : Array[(String, String)],
  test_files~ : Array[(String, String)],
  traceability_text~ : String,
) -> Json {
  // 1. 测试统计
  let test_items : Array[Json] = []
  let mut total_tests = 0
  let test_basenames : Array[String] = []
  for file in test_files {
    let count = trace_count_tests(file.1)
    total_tests = total_tests + count
    test_basenames.push(basename_of(file.0))
    let item : Map[String, Json] = Map([])
    item["path"] = Json::string(file.0)
    item["tests"] = Json::number(count.to_double())
    test_items.push(Json::object(item))
  }
  // 2. 规则定义统计
  let defined = trace_defined_ids(docs)
  let prefixes_map : Map[String, Int32] = Map([])
  let prefix_order : Array[String] = []
  for id in defined {
    let prefix = match id.split_once("-") {
      Some(pair) => pair.0.to_owned()
      None => "?"
    }
    match prefixes_map.get(prefix) {
      Some(n) => prefixes_map[prefix] = n + 1
      None => {
        prefix_order.push(prefix)
        prefixes_map[prefix] = 1
      }
    }
  }
  let prefixes_json : Map[String, Json] = Map([])
  for prefix in prefix_order {
    prefixes_json[prefix] = Json::number(
      (match prefixes_map.get(prefix) {
        Some(n) => n
        None => 0
      }).to_double(),
    )
  }
  // 3. traceability 引用检查
  let mentioned = trace_scan_ids(traceability_text)
  let untraced : Array[Json] = []
  for id in defined {
    if !mentioned.contains(id) {
      untraced.push(Json::string(id))
    }
  }
  let dangling_rules : Array[Json] = []
  for id in mentioned {
    if !defined.contains(id) {
      dangling_rules.push(Json::string(id))
    }
  }
  let test_basenames_set = test_basenames
  let refs = trace_mbt_refs(traceability_text)
  let dangling_files : Array[Json] = []
  let mentioned_basenames : Array[String] = []
  for ref_path in refs {
    let base = basename_of(ref_path)
    if !mentioned_basenames.contains(base) {
      mentioned_basenames.push(base)
    }
    let exists = all_files.contains(ref_path) ||
      all_files.contains("src/core/model/" + ref_path) ||
      all_files.contains("cmd/moonbit-anything/" + ref_path) ||
      test_basenames_set.contains(base) ||
      ({
        let found : Array[Bool] = []
        for path in all_files {
          if basename_of(path) == base {
            found.push(true)
          }
        }
        found.length() > 0
      })
    if !exists {
      dangling_files.push(Json::string(ref_path))
    }
  }
  let untested_files : Array[Json] = []
  for path in test_files {
    let base = basename_of(path.0)
    if !mentioned_basenames.contains(base) {
      untested_files.push(Json::string(path.0))
    }
  }
  let tests_obj : Map[String, Json] = Map([])
  tests_obj["total"] = Json::number(total_tests.to_double())
  tests_obj["files"] = Json::array(test_items)
  let rules_obj : Map[String, Json] = Map([])
  rules_obj["total"] = Json::number(defined.length().to_double())
  rules_obj["prefixes"] = Json::object(prefixes_json)
  let trace_obj : Map[String, Json] = Map([])
  trace_obj["mentioned_rules"] = Json::number(mentioned.length().to_double())
  trace_obj["untraced_rules"] = Json::array(untraced)
  trace_obj["dangling_rules"] = Json::array(dangling_rules)
  trace_obj["dangling_test_files"] = Json::array(dangling_files)
  trace_obj["test_files_without_traceability"] = Json::array(untested_files)
  let (docs_total, missing_index, missing_status, index_dangling) = trace_docs_inventory(
    docs,
  )
  let docs_obj : Map[String, Json] = Map([])
  docs_obj["total"] = Json::number(docs_total.to_double())
  let missing_index_json : Array[Json] = []
  for item in missing_index {
    missing_index_json.push(Json::string(item))
  }
  docs_obj["missing_from_index"] = Json::array(missing_index_json)
  let missing_status_json : Array[Json] = []
  for item in missing_status {
    missing_status_json.push(Json::string(item))
  }
  docs_obj["missing_status"] = Json::array(missing_status_json)
  let dangling_links_json : Array[Json] = []
  for item in index_dangling {
    dangling_links_json.push(Json::string(item))
  }
  docs_obj["index_dangling_links"] = Json::array(dangling_links_json)
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/trace@1")
  top["root"] = Json::string(root)
  top["tests"] = Json::object(tests_obj)
  top["rules"] = Json::object(rules_obj)
  top["traceability"] = Json::object(trace_obj)
  top["docs"] = Json::object(docs_obj)
  Json::object(top)
}

///|
/// 人读摘要行（稳定顺序）。
pub fn trace_summary_lines(report : Json) -> Array[String] {
  let lines : Array[String] = []
  match report {
    Object(top) => {
      let tests = match top.get("tests") {
        Some(Object(m)) => m
        _ => Map([])
      }
      let test_total = match tests.get("total") {
        Some(Number(n, ..)) => n.to_int()
        _ => 0
      }
      let test_files = match tests.get("files") {
        Some(Array(items)) => items.length()
        _ => 0
      }
      let rules = match top.get("rules") {
        Some(Object(m)) => m
        _ => Map([])
      }
      let rule_total = match rules.get("total") {
        Some(Number(n, ..)) => n.to_int()
        _ => 0
      }
      let trace = match top.get("traceability") {
        Some(Object(m)) => m
        _ => Map([])
      }
      let mentioned = match trace.get("mentioned_rules") {
        Some(Number(n, ..)) => n.to_int()
        _ => 0
      }
      let count_list = fn(m : Map[String, Json], key : String) -> Int32 {
        match m.get(key) {
          Some(Array(items)) => items.length()
          _ => 0
        }
      }
      lines.push(
        "tests=" +
        test_total.to_string() +
        " files=" +
        test_files.to_string() +
        " (static source count)",
      )
      lines.push("rules=" + rule_total.to_string())
      lines.push(
        "traceability: mentioned=" +
        mentioned.to_string() +
        " untraced=" +
        count_list(trace, "untraced_rules").to_string() +
        " dangling_rules=" +
        count_list(trace, "dangling_rules").to_string() +
        " dangling_test_files=" +
        count_list(trace, "dangling_test_files").to_string() +
        " test_files_without_traceability=" +
        count_list(trace, "test_files_without_traceability").to_string(),
      )
      let docs_obj = match top.get("docs") {
        Some(Object(m)) => m
        _ => Map([])
      }
      let docs_total = match docs_obj.get("total") {
        Some(Number(n, ..)) => n.to_int()
        _ => 0
      }
      lines.push(
        "docs: total=" +
        docs_total.to_string() +
        " missing_from_index=" +
        count_list(docs_obj, "missing_from_index").to_string() +
        " missing_status=" +
        count_list(docs_obj, "missing_status").to_string() +
        " index_dangling_links=" +
        count_list(docs_obj, "index_dangling_links").to_string(),
      )
    }
    _ => ()
  }
  lines
}
