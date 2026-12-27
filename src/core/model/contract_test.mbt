///|
test "CT-01 SHA-256 已知向量与输出格式" {
  assert_eq(
    @model.sha256_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    @model.sha256_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(@model.sha256_hex("abc").length(), 64)
}

///|
test "CT-01/CT-03 contract_text 确定性输出与 verify_contract 通过" {
  let recording = "{\"t\":\"header\"}\n"
  let known = ""
  let text = @model.contract_text("u", [
    ("recording.jsonl", recording),
    ("known-diffs.jsonl", known),
  ])
  let parsed = @json.parse(text.clamped_view())
  guard parsed
    is {
      "schema": String(schema),
      "unit": String(unit),
      "files": Object(files),
      ..
    } else {
    fail("bad contract")
  }
  assert_eq(schema, "moonbit-anything/contract@1")
  assert_eq(unit, "u")
  assert_eq(files.length(), 2)
  match files.get("recording.jsonl") {
    Some({ "sha256": String(hex), "bytes": Number(bytes, ..), .. }) => {
      assert_eq(hex, @model.sha256_hex(recording))
      assert_eq(bytes.to_int(), recording.length())
    }
    _ => fail("missing recording entry")
  }
  // 反向顺序输入仍得到同一文本（按文件名排序，确定性）
  let text2 = @model.contract_text("u", [
    ("known-diffs.jsonl", known),
    ("recording.jsonl", recording),
  ])
  assert_eq(text, text2)
  let mismatches = @model.verify_contract(text, "u", [
    ("recording.jsonl", recording),
    ("known-diffs.jsonl", known),
  ])
  assert_eq(mismatches.length(), 0)
}

///|
test "CT-03/CT-05 篡改与缺失被契约校验命中，unit 不一致报 InvalidFormat" {
  let recording = "{\"t\":\"header\"}\n{\"t\":\"call\",\"id\":\"c0001\",\"expect\":{\"exit\":0}}\n"
  let text = @model.contract_text("u", [("recording.jsonl", recording)])
  let tampered = recording.replace(old="\"exit\":0", new="\"exit\":1")
  let changed = @model.verify_contract(text, "u", [
    ("recording.jsonl", tampered),
  ])
  assert_eq(changed.length(), 1)
  assert_true(changed[0].contains("指纹不匹配 recording.jsonl"))
  let missing = @model.verify_contract(text, "u", [])
  assert_eq(missing.length(), 1)
  assert_true(missing[0].contains("缺失文件 recording.jsonl"))
  let code = try {
    let _ = @model.verify_contract(text, "other", [
      ("recording.jsonl", recording),
    ])
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(code, 4)
  let bad_schema = try {
    let _ = @model.verify_contract(
      "{\"schema\":\"x\",\"unit\":\"u\",\"files\":{}}",
      "u",
      [],
    )
    0
  } catch {
    err => err.exit_code()
  }
  assert_eq(bad_schema, 4)
}

///|
test "CS-53 / CT-05：空契约与事后新增未签名文件必须被拒" {
  let recording = "{\"t\":\"header\"}\n"
  let text = @model.contract_text("u", [("recording.jsonl", recording)])
  let extra = @model.verify_contract(text, "u", [
    ("recording.jsonl", recording),
    ("known-diffs.jsonl", "{\"case_id\":\"c0001\"}"),
  ]) catch {
    _ => fail("verify_contract failed")
  }
  assert_eq(extra.length(), 1)
  assert_true(extra[0].contains("未签名文件 known-diffs.jsonl"))
  let empty_contract = "{\"schema\":\"moonbit-anything/contract@1\",\"unit\":\"u\",\"files\":{}}"
  let empty = @model.verify_contract(empty_contract, "u", [
    ("recording.jsonl", recording),
  ]) catch {
    _ => fail("verify_contract failed")
  }
  let joined = empty.join("；")
  assert_true(joined.contains("contract.files 为空"))
  assert_true(joined.contains("未签名文件 recording.jsonl"))
}

///|
test "W53 / CT-05：manifest.json 纳入契约保护（未签名/篡改命中）" {
  let recording = "{\"t\":\"header\"}\n"
  let manifest = "{\"schema\":\"moonbit-anything/manifest@1\",\"unit\":\"u\",\"port\":\"p\"}"
  let signed = @model.contract_text("u", [
    (@model.manifest_file(), manifest),
    ("recording.jsonl", recording),
  ])
  let present : Array[(String, String)] = [
    (@model.manifest_file(), manifest),
    ("recording.jsonl", recording),
  ]
  assert_eq(@model.verify_contract(signed, "u", present).length(), 0)
  let tampered = manifest.replace(old="\"port\":\"p\"", new="\"port\":\"evil\"")
  let changed = @model.verify_contract(signed, "u", [
    (@model.manifest_file(), tampered),
    ("recording.jsonl", recording),
  ])
  assert_eq(changed.length(), 1)
  assert_true(changed[0].contains("指纹不匹配 manifest.json"))
  let unsigned = @model.contract_text("u", [("recording.jsonl", recording)])
  let miss = @model.verify_contract(unsigned, "u", present)
  assert_eq(miss.length(), 1)
  assert_true(miss[0].contains("未签名文件 manifest.json"))
}

///|
test "CS-92 contract_report_json 形状与 ok 语义" {
  let ok = @model.contract_report_json(
    unit="u",
    mode="check",
    files=["manifest.json", "recording.jsonl"],
    mismatches=[],
  )
  let text = ok.stringify()
  assert_true(
    text.contains("\"schema\":\"moonbit-anything/contract-report@1\""),
  )
  assert_true(text.contains("\"unit\":\"u\""))
  assert_true(text.contains("\"mode\":\"check\""))
  assert_true(text.contains("\"ok\":true"))
  assert_true(text.contains("\"manifest.json\""))
  let bad = @model.contract_report_json(
    unit="u",
    mode="check",
    files=["recording.jsonl"],
    mismatches=["指纹不匹配 recording.jsonl"],
  )
  assert_true(bad.stringify().contains("\"ok\":false"))
  assert_true(bad.stringify().contains("指纹不匹配 recording.jsonl"))
}
