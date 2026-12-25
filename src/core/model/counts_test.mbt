///|
test "VR-31 计数恒等式成立" {
  assert_true(@model.Counts::new(120, 118, 2, 0, 0).is_consistent())
  assert_true(@model.Counts::new(10, 4, 3, 3, 2).is_consistent())
}

///|
test "VR-31 计数恒等式被破坏时必须报不一致" {
  // matched + diff + skipped = 119 != 120
  assert_false(@model.Counts::new(120, 117, 2, 0, 0).is_consistent())
  // fallback 超过 matched
  assert_false(@model.Counts::new(10, 4, 3, 3, 5).is_consistent())
}
