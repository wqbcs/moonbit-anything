# skills

面向 agent（Claude Code / Codex 等）的可复用流程说明。每个目录一个 skill，`SKILL.md` 含 frontmatter（`name` / `description`）与步骤。

| skill | 用途 |
| --- | --- |
| [`port-unit/`](port-unit/SKILL.md) | 从录制开始移植一个 unit，逐块实现并回放验证 |
| [`review-diff/`](review-diff/SKILL.md) | 拿到 diff 后判断"端口缺陷 / 录制问题 / 归一化已覆盖"，并正确豁免 |
| [`record-fixture/`](record-fixture/SKILL.md) | 为待迁移程序生成合成录制并做脱敏检查 |

前置：本仓库的 CLI 需要先构建（未发布到包管理）：

```bash
moon build --target native --release
# 二进制：_build/native/release/build/cmd/moonbit-anything/moonbit-anything.exe
```

各 skill 的命令用 `mba` 代指：

```bash
alias mba='moon run --target native cmd/moonbit-anything --'
```

已安装二进制时也可直接写 `moonbit-anything`（等价，且省去构建时间）。

约定：

- 命令一律用 `mba`（= `moon run --target native cmd/moonbit-anything --`）或已安装的 `moonbit-anything` 二进制名，加内建子命令（`replay` / `reduce` / `contract`；不再有 `node driver.mjs`）；
- 任何"提高通过率"的做法都必须先改规格（`docs/03-spec/`）再改实现；
- 禁止引导硬编码、跳过错误分支、回退原程序（对应 VR-19/VR-14/VR-17）。
