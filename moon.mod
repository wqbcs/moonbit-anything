// moonbit-anything 模块元数据（新格式，见 S-29）
// namespace 与 repository 于 2026-12-26 按用户指示写入（wqbcs/moonbit-anything）

name = "wqbcs/moonbit-anything"

version = "0.0.1"

readme = "README.md"

repository = "https://github.com/wqbcs/moonbit-anything"

license = "Apache-2.0"

keywords = [ "migration", "porting", "differential-testing", "testing", "cli" ]

description = "Record a program's observable behavior, replay it against a MoonBit port, and gate the difference."

preferred_target = "native"

import {
  "gmlewis/sha256@0.18.4",
}
