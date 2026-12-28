---
name: review-diff
description: 用 mba 得到一个 diff 报告后，判断每条差异是"端口的真实缺陷"还是"归一化/录制不足"，并给出正确处置。当用户问"这个 diff 说明什么""为什么 gate 不过""这些差异能豁免吗"，或需要决定是否修改归一化规则时使用。
---
> 本文命令用 `mba` 代指：`alias mba='moon run --target native cmd/moonbit-anything --'`
> （CLI 需要先 `moon build --target native --release`；未安装到 PATH 时不要直接写 `moonbit-anything`）


# 处理 diff 差异

## 何时用

`mba diff` 或 `gate` 报出差异后，需要逐条定性。

## 判定顺序（固定）

1. **看 kind**

   | kind | 含义 | 典型处置 |
   | --- | --- | --- |
   | `exit` / `missing` / `extra` / `error` / `error-missing` / `timeout` | 硬失败，**不可豁免**（VR-14） | 修端口，不改规则 |
   | `stdout` / `stderr` | 输出不同 | 先排查是否只是格式/换行 |
   | `body-field` / `http-body` | 结构化字段不同（含 `$.path`） | 按路径定位到具体字段 |
   | `http-status` / `http-header` | HTTP 语义不同 | 头差异先确认是否易变头（`date`/`etag` 已被归一） |
   | `files` | 声明的副作用文件不同 | 检查端口是否真的写了文件 |
   | `suspected-hardcode` | 端口源码命中 ≥3 个录制字面量 | **必须**改实现，不接受豁免 |

2. **判断是否归一化不足**

   依次问：
   - 差异是否只在换行/行尾空白？→ 第 1/3 步归一已覆盖，说明端口输出真实不同
   - 是否含 ANSI 颜色码？→ 第 2 步已覆盖
   - 是否含绝对路径？→ 第 5 步已覆盖（`<home>`/`<tmp>`/`<root>`）
   - 是否含时间戳？→ 第 6 步仅在录制声明 `nondeterministic:["time"]` 时生效
   - 是否 HTTP 易变头？→ 第 8 步已覆盖（`date`/`etag`/`set-cookie`/`server`/`content-length`）

   以上都不成立 → 大概率是**端口的真实缺陷**。

3. **决定是否豁免**

   只有"已知且可解释的差异"才允许写进 `known-diffs.jsonl`：

   ```json
   {"case_id":"c0007","kind":"stdout","reason":"版本号字符串","reviewer":"<你的名字>"}
   ```

   - 缺 `reviewer` 或缺 `reason` 会被拒绝（VR-11）
   - 必须用 `--accept-known-diffs N` 显式接受，`N` 与条目数不相等即失败（VR-10）
   - 豁免比例 >20% 会在 `not_proven` 首行告警（VR-12）

## 常见误判

| 现象 | 正确结论 |
| --- | --- |
| "端口输出一样但 gate 不过" | 检查 `not_proven` 与 `warnings`：可能是硬编码告警或豁免计数不符 |
| "只差一个换行" | 归一化已处理尾部换行；若仍差异，说明中间内容不同 |
| "录制的 URL 里有临时端口" | 属录制问题：`$PORT` 占位符（RF-31），不是端口缺陷 |
| "改了归一化就过了" | 归一化属于规格（VR-01），改它必须走文档 + ADR，不能为提高通过率而改 |
| "把报错的用例从录制里删掉就过了" | 禁止：删改录制等于伪造证据（且契约会报 `contract-mismatch`）；应修端口的错误分支（`error-missing` 等） |

## 交付要求

- 每条差异都要有一句结论（端口问题 / 录制问题 / 归一化已覆盖 / 豁免）
- 任何豁免都必须在交付说明里列出 `reason` 与 `reviewer`
