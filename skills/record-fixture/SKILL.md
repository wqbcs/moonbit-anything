---
name: record-fixture
description: 为一个待迁移的程序生成 mba 可用的合成录制（recording.jsonl + manifest.json），并在提交前做脱敏检查。当用户要求"给这个程序建录制/生成测试夹具/准备可回放的数据"，或需要把已有测试转成录制时使用。
---
> 本文命令用 `mba` 代指：`alias mba='moon run --target native cmd/moonbit-anything --'`
> （CLI 需要先 `moon build --target native --release`；未安装到 PATH 时不要直接写 `moonbit-anything`）


# 生成可回放的录制

## 何时用

- 还没有 `recording.jsonl`，但要用 mba 验证端口
- 已有测试用例，想把它们转成"输入 + 观测"的录制

## 原则

1. **只用合成数据**：不得使用真实用户数据、真实密钥、真实业务响应
2. **录制在端口之前产生**：录制描述的是**原程序**，不是端口
3. **可重放**：时钟、随机数、端口号必须固定或占位化

## 步骤

1. **准备输入集**

   写一份 RF-32 的 input-set：

   ```json
   {"schema":"moonbit-anything/input-set@1","unit":"my-cli","target":"js",
    "items":[{"id":"c9001","kind":"argv","argv":["--help"],"stdin":""}]}
   ```

2. **用内建 `replay --plan` 跑原程序并产出观测**

   ```bash
   mba replay <录制路径> --plan input-set.json \
     --entry <原程序入口> --out observed-original.jsonl
   ```

   > 位置参数 `<录制路径>` 只用于提供 header（unit/target），保证与后续比对一致；计划项 id 必须满足 RF-10（`c` + ≥4 位数字）。

3. **规范化为录制**

   ```bash
   mba record <unit> --observed observed-original.jsonl \
     --entry <原程序入口> --dir .mbt-anything/units/<unit>
   ```

   生成 `recording.jsonl` + `manifest.json`，并自动通过 RF-35…RF-38 的自校验。

4. **脱敏检查（必须）**

   ```bash
   mba scan <unit>
   ```

   命中即退出码 1，**不得提交**。命中常见模式：PEM 私钥、`sk-`、`AKIA…`、`ghp_`、≥40 位十六进制。

5. **声明非确定性**

   录制里包含时间戳/随机值时，在 `record` 时用 `--nondeterministic` 声明（不要手改 header：只改 header 不改 manifest，MF-13 会告警）：

   ```bash
   mba record <unit> --observed observed-original.jsonl \
     --entry <原程序入口> --dir .mbt-anything/units/<unit> \
     --nondeterministic "time"
   ```

   同步写入 recording header 与 manifest `nondeterministic`（W41 / CS-52）；未声明时回放会报差异（第 6 步归一化只在声明后生效）。

## 常见错误

| 错误 | 后果 |
| --- | --- |
| 用真实线上响应做录制 | 违反 RF-20；提交即事故 |
| 忘记固定端口 | URL 里出现随机端口 → 每条用例都差异（用 `$PORT`，RF-31） |
| 手工编辑录制里的 `expect` | 录制必须来自真实运行；手写值等于伪造证据 |
| 录制里含真实密钥 | `scan` 会拦下，但更应在采集阶段就避免 |

## 完成标准

- `mba scan <unit>` 退出码 0
- 用内建 `replay`（或 `replay --plan`）再跑一次原程序，`diff` 与原录制一致（证明可重放）
- `manifest.json` 的 `targets`/`recordings` 自洽（`parse_manifest` 能通过）
