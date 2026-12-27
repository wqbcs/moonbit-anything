///|
test "VR-T01 CRLF 归一为 LF" {
  assert_eq(@model.normalize_newlines("a\r\nb\r\n"), "a\nb\n")
  assert_eq(@model.normalize_newlines("a\nb\n"), "a\nb\n")
}

///|
test "VR-01 结尾至多一个换行" {
  assert_eq(@model.normalize_final_newline("a\n\n\n"), "a\n")
  assert_eq(@model.normalize_final_newline("a"), "a")
  assert_eq(@model.normalize_final_newline("a\n"), "a\n")
}

///|
test "RF-33 读取容忍 CRLF 后不产生差异" {
  let recorded = "hello\n"
  let observed_crlf = "hello\r\n"
  assert_eq(
    @model.normalize_minimal(observed_crlf),
    @model.normalize_minimal(recorded),
  )
}

///|
test "VR-01 第 2 步：剥离 ANSI 颜色码" {
  let esc = match (27).to_char() {
    Some(ch) => String::from_array([ch])
    None => ""
  }
  let colored = esc + "[31mred" + esc + "[0m"
  assert_eq(@model.strip_ansi(colored), "red")
}

///|
test "VR-01 第 3 步：删除行尾空白" {
  assert_eq(
    @model.strip_trailing_spaces("a  " + @model.nl() + "b\t"),
    "a" + @model.nl() + "b",
  )
}

///|
test "VR-01 第 5 步：路径占位符归一" {
  assert_true(@model.normalize_paths("/tmp/x/file").contains("<tmp>"))
  assert_true(@model.normalize_paths("/home/u/f").contains("<home>"))
}

///|
test "VR-01 第 6 步：时间戳归一" {
  let text = "at 2026-01-01T00:00:00Z done"
  assert_true(@model.normalize_timestamps(text).contains("<ts>"))
  let no_ts = "no timestamp here"
  assert_eq(@model.normalize_timestamps(no_ts), no_ts)
}

///|
test "完整管线顺序固定且可关闭" {
  let input = "a  "
  let out = @model.normalize_pipeline(
    input,
    normalize_ansi_flag=false,
    normalize_paths_flag=false,
    normalize_time=false,
  )
  assert_eq(out, "a")
}

///|
test "VR-01 第 2 步：OSC 标题序列也要剥离" {
  let esc = match (27).to_char() {
    Some(ch) => String::from_array([ch])
    None => ""
  }
  let bel = match (7).to_char() {
    Some(ch) => String::from_array([ch])
    None => ""
  }
  let osc = esc + "]0;title" + bel + "body"
  assert_eq(@model.strip_ansi(osc), "body")
}

///|
test "VR-01 第 6 步：非法月份不被当作时间戳" {
  let text = "2026-13-99T99:99:99Z"
  assert_eq(@model.normalize_timestamps(text), text)
}

///|
test "VR-01 未终止的 CSI/OSC 只丢控制字符，不吞后续内容" {
  let esc = match (27).to_char() {
    Some(ch) => String::from_array([ch])
    None => ""
  }
  // `ESC[31X` 其实是合法 CSI（X 是终止字节），会被整体剥离
  assert_eq(@model.strip_ansi("a" + esc + "[31X"), "a")
  // 未终止：只丢 ESC，其余保留
  assert_true(@model.strip_ansi("a" + esc + "[31").has_prefix("a["))
  // OSC 未终止：仅丢 ESC，其余原样保留
  let osc_open = @model.strip_ansi("a" + esc + "]0;title")
  assert_true(osc_open.has_prefix("a"))
}

///|
test "VR-01 第 6 步：非法日/时不归一" {
  assert_eq(
    @model.normalize_timestamps("2026-01-99T99:99:99Z"),
    "2026-01-99T99:99:99Z",
  )
  assert_eq(
    @model.normalize_timestamps("2026-00-10T00:00:00Z"),
    "2026-00-10T00:00:00Z",
  )
}

///|
test "CS-50 路径根构造与录制期占位符替换" {
  let roots = @model.path_roots_from_env(
    Some(" /home/alice "),
    Some("/proj"),
    None,
  )
  assert_eq(
    @model.placeholder_paths_with("/home/alice/data/x", roots),
    "$HOME/data/x",
  )
  assert_eq(
    @model.placeholder_paths_with("/proj/build/out", roots),
    "$ROOT/build/out",
  )
  assert_eq(@model.placeholder_paths_with("/other/x", roots), "/other/x")
  // 互逆：比较期把占位符与真实路径归一到同一形式
  assert_eq(
    @model.normalize_paths_with("$HOME/data/x", roots),
    @model.normalize_paths_with("/home/alice/data/x", roots),
  )
  let value : Json = {
    "stdout": "/proj/a",
    "n": 1,
    "nested": ["/home/alice/b"],
  }
  let replaced = @model.placeholder_json_paths(value, roots)
  assert_true(replaced.stringify().contains("\"$ROOT/a\""))
  assert_true(replaced.stringify().contains("\"$HOME/b\""))
  assert_true(replaced.stringify().contains("\"n\":1"))
}

///|
test "VR-01 第 7 步：耗时数字与内存数字归一（仅 ms/mb）" {
  assert_eq(
    @model.normalize_elapsed_numbers("took 12.5ms then 7 ms done"),
    "took <ms> then <ms> done",
  )
  assert_eq(@model.normalize_elapsed_numbers("12msec"), "12msec")
  assert_eq(@model.normalize_elapsed_numbers("3msx"), "3msx")
  assert_eq(@model.normalize_elapsed_numbers("v1.2ms"), "v1.2ms")
  assert_eq(@model.normalize_elapsed_numbers("took 5s"), "took 5s")
  assert_eq(
    @model.normalize_memory_numbers("used 64MB, peak 128 mb, was 256Mb"),
    "used <mb>, peak <mb>, was <mb>",
  )
  assert_eq(@model.normalize_memory_numbers("100 mbps"), "100 mbps")
  assert_eq(
    @model.normalize_metric_numbers("12ms 64mb", elapsed=true, memory=false),
    "<ms> 64mb",
  )
  assert_eq(
    @model.normalize_metric_numbers("12ms 64mb", elapsed=false, memory=true),
    "12ms <mb>",
  )
  assert_eq(
    @model.normalize_metric_numbers("12ms 64mb", elapsed=false, memory=false),
    "12ms 64mb",
  )
}

///|
test "W57 / VR-01 第 5 步：占位符路径跨 OS 分隔符等价" {
  let roots = @model.PathRoots::new("", "/proj", "")
  assert_eq(
    @model.normalize_paths_with("$ROOT\\out\\a.txt\n", roots),
    @model.normalize_paths_with("/proj/out/a.txt\n", roots),
  )
  assert_eq(
    @model.normalize_paths_with("$ROOT\\out\\a.txt\n", roots),
    "<root>/out/a.txt\n",
  )
  // 非占位符文本中的反斜杠不被改写
  assert_eq(@model.normalize_paths_with("a\\b", roots), "a\\b")
  // 路径尾遇到终止符即停止，后续文本保持原样
  let roots2 = @model.PathRoots::new("", "", "/tmp")
  assert_eq(
    @model.normalize_paths_with("/tmp\\x\\y\"tail\\z", roots2),
    "<tmp>/x/y\"tail\\z",
  )
}

///|
test "W58 / VR-01 第 5 步：Windows 风格根路径大小写不敏感（POSIX 仍敏感）" {
  let roots = @model.PathRoots::new("C:\\Users\\Ada", "", "")
  assert_eq(
    @model.normalize_paths_with("c:\\users\\ada\\out\\x.txt", roots),
    "<home>/out/x.txt",
  )
  assert_eq(
    @model.normalize_paths_with("C:\\Users\\Ada\\out\\x.txt", roots),
    "<home>/out/x.txt",
  )
  let posix = @model.PathRoots::new("/Home/Ada", "", "")
  assert_eq(
    @model.normalize_paths_with("/home/ada/out", posix),
    "/home/ada/out",
  )
  assert_eq(@model.normalize_paths_with("/Home/Ada/out", posix), "<home>/out")
}

///|
test "W68 / CS-73 placeholder_path_with 与 restore_path_placeholders（input.cwd）" {
  let roots = @model.PathRoots::new("/home/u", "/proj", "/tmp")
  assert_eq(
    @model.placeholder_path_with("/proj/work/sub", roots),
    "$ROOT/work/sub",
  )
  assert_eq(@model.placeholder_path_with("/other/x", roots), "/other/x")
  assert_eq(
    @model.restore_path_placeholders("$ROOT/work/sub", roots),
    "/proj/work/sub",
  )
  assert_eq(@model.restore_path_placeholders("$HOME/x", roots), "/home/u/x")
  assert_eq(@model.restore_path_placeholders("$TMP/y", roots), "/tmp/y")
  // Windows 根：正斜杠/反斜杠与大小写变体均可命中
  let win = @model.PathRoots::new("", "C:\\Users\\Ada", "")
  assert_eq(@model.placeholder_path_with("c:/users/ada/out", win), "$ROOT/out")
  assert_eq(
    @model.placeholder_path_with("C:\\Users\\Ada\\out", win),
    "$ROOT\\out",
  )
  // 空根不还原（保留占位符）
  let empty = @model.PathRoots::new("", "", "")
  assert_eq(@model.restore_path_placeholders("$ROOT/x", empty), "$ROOT/x")
}

///|
test "W96 / CS-101 placeholder_json_paths 支持 Windows 根分隔符/大小写变体" {
  let win = @model.PathRoots::new("", "C:\\Users\\Ada", "")
  let value : Json = {
    "stdout": "c:/users/ada/out.txt and C:\\Users\\Ada\\cfg",
    "n": 1,
  }
  let replaced = @model.placeholder_json_paths(value, win)
  assert_true(replaced.stringify().contains("$ROOT/out.txt and $ROOT\\\\cfg"))
  assert_true(replaced.stringify().contains("\"n\":1"))
}
