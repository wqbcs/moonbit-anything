///|
test "VR-26 必须输出四个维度" {
  let items : Array[String] = []
  let np = @model.NotProven::new(4, 6, items, items, false)
  let lines = np.lines()
  assert_eq(lines.length(), 4)
  assert_eq(lines[0], "错误分支未覆盖 (2/6)")
  assert_eq(lines[3], "新输入探测：未做")
}

///|
test "VR-27 无法计算时必须写明原因" {
  let items : Array[String] = []
  let np = @model.NotProven::new(0, 0, items, items, true)
  let lines = np.lines()
  assert_true(lines[0].contains("无法计算"))
  assert_true(lines[1].contains("无法计算"))
  assert_true(lines[2].contains("无法计算"))
  assert_eq(lines[3], "新输入探测：已运行")
}

///|
test "VR-26 已覆盖维度按顿号连接" {
  let dims : Array[String] = ["argv:3", "stdin:1"]
  let surfaces : Array[String] = ["files"]
  let np = @model.NotProven::new(2, 2, dims, surfaces, true)
  let lines = np.lines()
  assert_eq(lines[1], "未覆盖输入维度：argv:3、stdin:1")
  assert_eq(lines[2], "未校验观测面：files")
}
