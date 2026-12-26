///|
/// 一条字段级差异（docs/03-spec/verdict-rules.md `body-field`）
/// 字段顺序：path, expected, actual
pub struct FieldDiff(String, String, String)

///|
pub fn FieldDiff::new(
  path : String,
  expected : String,
  actual : String,
) -> FieldDiff {
  FieldDiff(path, expected, actual)
}

///|
pub fn FieldDiff::path(self : FieldDiff) -> String {
  self.0
}

///|
pub fn FieldDiff::expected(self : FieldDiff) -> String {
  self.1
}

///|
pub fn FieldDiff::actual(self : FieldDiff) -> String {
  self.2
}

///|
fn absent_marker() -> String {
  "<absent>"
}

///|
fn render(value : Json) -> String {
  value.stringify()
}

///|
/// 只有 `[A-Za-z0-9_-]+` 的键可以不加引号（空键也必须加引号）
fn needs_quoted_key(key : String) -> Bool {
  if key.length() == 0 {
    return true
  }
  let mut i = 0
  while i < key.length() {
    match key.get_char(i) {
      Some(ch) =>
        if (ch.is_ascii_alphabetic() || ch.is_ascii_digit()) ||
          ch == '_' ||
          ch == '-' {
          i = i + 1
          continue
        }
      None => ()
    }
    return true
  }
  false
}

///|
fn quoted_key(key : String) -> String {
  let escaped = key
    .replace_all(old="\\", new="\\\\")
    .replace_all(old="\"", new="\\\"")
    .replace_all(old="\n", new="\\n")
    .replace_all(old="\r", new="\\r")
    .replace_all(old="\t", new="\\t")
  "[\"" + escaped + "\"]"
}

///|
/// 生成子路径：普通键用 `.key`，其余键用 `["key"]`（VR-33）
pub fn child_path(path : String, key : String) -> String {
  if needs_quoted_key(key) {
    path + quoted_key(key)
  } else {
    path + "." + key
  }
}

///|
fn compare_into(
  path : String,
  expected : Json,
  actual : Json,
  strict : Bool,
  tolerance : Double,
  roots : PathRoots,
  elapsed : Bool,
  memory : Bool,
  out : Array[FieldDiff],
) -> Unit {
  match (expected, actual) {
    (Null, Null) => ()
    (True, True) => ()
    (False, False) => ()
    (String(a), String(b)) =>
      // CS-50 / VR-01 第 5 步：JSON 字符串叶子同样归一路径占位符（strict 下也保留）；
      // W40 / VR-01 第 7 步：按 header 声明归一味耗时/内存数字（仅非 strict）
      if normalize_metric_numbers(
          normalize_paths_with(a, roots),
          elapsed~,
          memory~,
        ) !=
        normalize_metric_numbers(
          normalize_paths_with(b, roots),
          elapsed~,
          memory~,
        ) {
        out.push(FieldDiff(path, render(expected), render(actual)))
      }
    (Number(a, repr=ra), Number(b, repr=rb)) => {
      // 上游解析器对超范围字面量给 ±∞ 并把原文留在 repr；此时必须比 repr，
      // 否则两个不同的大整数会被判相等（S-32）。
      let equal = if a.is_inf() && b.is_inf() {
        match (ra, rb) {
          (Some(x), Some(y)) => x == y
          _ => false
        }
      } else {
        numbers_equal(a, b, strict~, tolerance~)
      }
      if !equal {
        out.push(FieldDiff(path, render(expected), render(actual)))
      }
    }
    (Array(a), Array(b)) => {
      let common = if a.length() < b.length() { a.length() } else { b.length() }
      let mut i = 0
      while i < common {
        compare_into(
          "\{path}[\{i}]",
          a[i],
          b[i],
          strict,
          tolerance,
          roots,
          elapsed,
          memory,
          out,
        )
        i = i + 1
      }
      if a.length() != b.length() {
        out.push(
          FieldDiff(
            "\{path}.length",
            a.length().to_string(),
            b.length().to_string(),
          ),
        )
      }
    }
    (Object(a), Object(b)) => {
      for entry in a {
        let key = entry.0
        let expected_value = entry.1
        match b.get(key) {
          Some(actual_value) =>
            compare_into(
              child_path(path, key),
              expected_value,
              actual_value,
              strict,
              tolerance,
              roots,
              elapsed,
              memory,
              out,
            )
          None =>
            out.push(
              FieldDiff(
                child_path(path, key),
                render(expected_value),
                absent_marker(),
              ),
            )
        }
      }
      for entry in b {
        let key = entry.0
        if a.get(key) is None {
          out.push(
            FieldDiff(child_path(path, key), absent_marker(), render(entry.1)),
          )
        }
      }
    }
    _ => out.push(FieldDiff(path, render(expected), render(actual)))
  }
}

///|
/// 结构化比较两棵 JSON，返回按字段路径定位的差异（补 `body-field` 的路径需求；
/// `tiye/recollect` 面向状态同步，不提供人读路径，见 R-15）。
pub fn compare_json(
  expected : Json,
  actual : Json,
  strict? : Bool,
  tolerance? : Double,
  roots? : PathRoots,
  elapsed? : Bool,
  memory? : Bool,
) -> Array[FieldDiff] {
  compare_json_at(
    "$",
    expected,
    actual,
    strict?,
    tolerance?,
    roots?,
    elapsed?,
    memory?,
  )
}

///|
/// 从指定路径开始比较（用于把 expect 的键前缀带进报告，如 `$.body.title`）
pub fn compare_json_at(
  path : String,
  expected : Json,
  actual : Json,
  strict? : Bool,
  tolerance? : Double,
  roots? : PathRoots,
  elapsed? : Bool,
  memory? : Bool,
) -> Array[FieldDiff] {
  let out : Array[FieldDiff] = []
  let is_strict = match strict {
    Some(flag) => flag
    None => false
  }
  let tol = match tolerance {
    Some(value) => value
    None => 1.0e-9
  }
  let path_roots = match roots {
    Some(value) => value
    None => PathRoots::none()
  }
  let elapsed_on = match elapsed {
    Some(flag) => flag
    None => false
  }
  let memory_on = match memory {
    Some(flag) => flag
    None => false
  }
  compare_into(
    path, expected, actual, is_strict, tol, path_roots, elapsed_on, memory_on, out,
  )
  // VR-01 第 9 步：输出按路径排序，保证报告稳定（不依赖 Map 迭代顺序）
  out.sort_by(fn(a : FieldDiff, b : FieldDiff) -> Int32 {
    if a.path() < b.path() {
      -1
    } else if a.path() > b.path() {
      1
    } else {
      0
    }
  })
  out
}
