///|
test "变异是确定性的：同输入同变体必同结果" {
  assert_eq(@model.mutate("abc", 0), @model.mutate("abc", 0))
  assert_eq(@model.mutate("abc", 0), "abcx")
  assert_eq(@model.mutate("abc", 1), "ab")
  assert_eq(@model.mutate("abc", 2), "abcc")
  assert_eq(@model.mutate("abc", 3), "aabc")
  assert_eq(@model.mutate("abc", 4), "__fuzz__")
  assert_eq(@model.mutate("abc", 5), "xbc")
  assert_eq(@model.mutate("abc", 6), @model.mutate("abc", 0))
}

///|
test "空输入也能安全变异" {
  assert_eq(@model.mutate("", 0), "x")
  assert_eq(@model.mutate("", 1), "x")
  assert_eq(@model.mutate("", 2), "xx")
  assert_eq(@model.mutate("", 3), "X")
  assert_eq(@model.mutate("", 4), "__fuzz__")
  assert_eq(@model.mutate("", 5), "x")
}

///|
test "generate_variants 数量与顺序固定" {
  let inputs : Array[String] = ["a", "b"]
  let variants = @model.generate_variants(inputs, 2)
  assert_eq(variants.length(), 4)
  assert_eq(variants[0], "ax")
  assert_eq(variants[1], "")
  assert_eq(variants[2], "bx")
}

///|
test "变异按码点切割，不产生孤立代理项" {
  let face = match (0x1F600).to_char() {
    Some(ch) => ch
    None => 'x'
  }
  let emoji = String::from_array([face])
  let removed = @model.mutate(emoji, 1)
  assert_eq(removed, "")
  let doubled = @model.mutate(emoji, 2)
  assert_eq(doubled.char_length(), 2)
}
