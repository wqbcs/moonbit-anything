///|
test "RF-23 检出 PEM 私钥头" {
  let findings = @model.scan_secrets("-----BEGIN RSA PRIVATE KEY-----\nabc")
  assert_eq(findings.length(), 1)
  assert_eq(findings[0].rule(), "private-key")
}

///|
test "RF-23 检出 sk- 长 token" {
  let findings = @model.scan_secrets("token=sk-abcdefghijklmnopqrstuvwx end")
  assert_eq(findings.length(), 1)
  assert_eq(findings[0].rule(), "openai-key")
}

///|
test "RF-23 检出 AWS access key" {
  let findings = @model.scan_secrets("AKIAABCDEFGHIJKLMNOP end")
  assert_eq(findings.length(), 1)
  assert_eq(findings[0].rule(), "aws-access-key")
}

///|
test "RF-23 检出 40 位十六进制" {
  let findings = @model.scan_secrets(
    "hash 0123456789abcdef0123456789abcdef01234567 ok",
  )
  assert_eq(findings.length(), 1)
  assert_eq(findings[0].rule(), "hex-40")
}

///|
test "RF-23 普通录制文本不得误报" {
  let normal = "{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"stdout\":\"hello world\"}}"
  assert_eq(@model.scan_secrets(normal).length(), 0)
}

///|
test "RF-23 超长十六进制也要检出（sample 截断到 40 位）" {
  let long = "0123456789abcdef0123456789abcdef0123456789abcdef"
  let findings = @model.scan_secrets(long)
  assert_eq(findings.length(), 1)
  assert_eq(findings[0].sample().length(), 40)
}

///|
test "RF-23 单词内部的前缀不得误报（task- / highp_ / xAKIA / g+hex）" {
  assert_eq(@model.scan_secrets("task-abcdefghijklmnopqrstuvwx").length(), 0)
  assert_eq(
    @model.scan_secrets("highp_abcdefghijklmnopqrstuvwxyz012345").length(),
    0,
  )
  assert_eq(@model.scan_secrets("xAKIAABCDEFGHIJKLMNOP").length(), 0)
  assert_eq(
    @model.scan_secrets("g0123456789abcdef0123456789abcdef01234567").length(),
    0,
  )
}
