///|
/// CT-01 / ADR-0013：文件指纹 = 内容 UTF-8 字节的 SHA-256（64 位小写十六进制）。
/// 依赖生态包 `gmlewis/sha256@0.18.4`（纯 MoonBit，js/native 双后端；不重复造轮子）。
pub fn sha256_hex(text : String) -> String {
  sha256_hex_bytes(@utf8.encode(text))
}

///|
/// CT-01：任意字节的 SHA-256（HTTP 回放按 RF-18 哈希 body 时复用）。
pub fn sha256_hex_bytes(bytes : BytesView) -> String {
  let digest = @sha256.Digest::new()
  for b in bytes {
    digest.write(b)
  }
  digest.check_sum()
}

///|
/// CT-01：生成 `contract.json` 文本。`files` 为 (文件名, 内容) 列表，按文件名排序输出（确定性）。
/// 结构：`{"schema":"moonbit-anything/contract@1","unit":"<unit>","files":{"<name>":{"sha256":"<hex>","bytes":<n>}}}`。
pub fn contract_text(unit : String, files : Array[(String, String)]) -> String {
  let sorted : Array[(String, String)] = files.copy()
  sorted.sort_by(fn(a : (String, String), b : (String, String)) -> Int32 {
    if a.0 < b.0 {
      -1
    } else if a.0 > b.0 {
      1
    } else {
      0
    }
  })
  let file_map : Map[String, Json] = Map([])
  for pair in sorted {
    let entry : Map[String, Json] = Map([])
    entry["sha256"] = Json::string(sha256_hex(pair.1))
    entry["bytes"] = Json::number(@utf8.encode(pair.1).length().to_double())
    file_map[pair.0] = Json::object(entry)
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/contract@1")
  top["unit"] = Json::string(unit)
  top["files"] = Json::object(file_map)
  Json::object(top).stringify() + nl()
}

///|
/// CT-03/CT-05：校验 contract 与实际文件内容。返回不匹配描述（空数组 = 通过）。
/// contract 格式错误 / unit 不一致 → `InvalidFormat`（退出码 4）。
/// `present` 为当前实际读到的 (文件名, 内容)；contract 里列出但 `present` 没有的文件记为缺失。
pub fn verify_contract(
  contract_text_value : String,
  unit_expected : String,
  present : Array[(String, String)],
) -> Array[String] raise EngineError {
  let parsed = @json.parse(contract_text_value.clamped_view()) catch {
    _ => raise error_invalid_format("contract", "不是合法 JSON")
  }
  let obj = match parsed {
    Object(map) => map
    _ => raise error_invalid_format("contract", "根必须是对象")
  }
  let schema = match obj.get("schema") {
    Some(String(text)) => text
    _ => raise error_invalid_format("contract", "缺少 schema")
  }
  if schema != "moonbit-anything/contract@1" {
    raise error_invalid_format("contract", "不支持的 schema: \{schema}")
  }
  let unit = match obj.get("unit") {
    Some(String(text)) => text
    _ => raise error_invalid_format("contract", "缺少 unit")
  }
  if unit_expected != "" && unit != unit_expected {
    raise error_invalid_format(
      "contract", "unit 与目录名不一致（CT-04）",
    )
  }
  let files = match obj.get("files") {
    Some(Object(map)) => map
    _ => raise error_invalid_format("contract", "files 必须是对象")
  }
  let mismatches : Array[String] = []
  // CT-03/CT-05：空契约（未签名任何文件）不得被视为已签名
  if files.length() == 0 {
    mismatches.push(
      "contract.files 为空（未签名任何文件；contract --write 可重签）",
    )
  }
  for entry in files {
    let name = entry.0
    let expected_sha = match entry.1 {
      Object(map) =>
        match map.get("sha256") {
          Some(String(text)) => text
          _ => ""
        }
      _ => ""
    }
    if expected_sha == "" {
      mismatches.push(name + ": contract 条目缺少 sha256")
    } else {
      let mut found : String? = None
      for pair in present {
        if pair.0 == name {
          found = Some(pair.1)
        }
      }
      match found {
        None =>
          mismatches.push(
            "缺失文件 " +
            name +
            "（contract 期望 sha256=" +
            expected_sha[:12].to_owned() +
            "…）",
          )
        Some(content) => {
          let actual = sha256_hex(content)
          if actual != expected_sha {
            mismatches.push(
              "指纹不匹配 " +
              name +
              "：期望 sha256=" +
              expected_sha +
              "，实际 sha256=" +
              actual,
            )
          }
        }
      }
    }
  }
  // CT-05：实际存在但未签名的受保护文件必须命中（防事后新增 known-diffs/fuzz 绕过）
  for pair in present {
    if !files.contains(pair.0) {
      mismatches.push(
        "未签名文件 " +
        pair.0 +
        "（contract.json 未覆盖；contract --write 可重签）",
      )
    }
  }
  mismatches.sort()
  mismatches
}

///|
/// W87 / CS-92：`contract --json` 报告（`moonbit-anything/contract-report@1`）：
/// `{schema, unit, mode, ok, files:[name], mismatches:[...]}`；`ok = mismatches.length() == 0`。
pub fn contract_report_json(
  unit~ : String,
  mode~ : String,
  files~ : Array[String],
  mismatches~ : Array[String],
) -> Json {
  let file_items : Array[Json] = []
  for name in files {
    file_items.push(Json::string(name))
  }
  let mis_items : Array[Json] = []
  for item in mismatches {
    mis_items.push(Json::string(item))
  }
  let top : Map[String, Json] = Map([])
  top["schema"] = Json::string("moonbit-anything/contract-report@1")
  top["unit"] = Json::string(unit)
  top["mode"] = Json::string(mode)
  top["ok"] = Json::boolean(mismatches.length() == 0)
  top["files"] = Json::array(file_items)
  top["mismatches"] = Json::array(mis_items)
  Json::object(top)
}
