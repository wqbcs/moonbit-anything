---
name: port-unit
description: 用 mba 把一个已录制的 unit（命令行程序或库）逐块移植到 MoonBit，并在每一步用录制回放验证。当用户要求"用 mba 移植/重写/搬一个功能到 MoonBit"、"把这段 Node 代码改成 MoonBit 并验证"，或需要在 MoonBit 项目里建立第一个可回放的迁移闭环时使用。
---
> 本文命令用 `mba` 代指：`alias mba='moon run --target native cmd/moonbit-anything --'`
> （CLI 需要先 `moon build --target native --release`；未安装到 PATH 时不要直接写 `moonbit-anything`）


# 移植一个 unit

## 何时用

- 已有（或刚生成）一个 unit 的 `recording.jsonl`
- 目标是把原程序的一部分逻辑用 MoonBit 重写，并且**要有证据**证明行为没变

## 前置检查

```bash
moon version            # 记录工具链版本，写进报告的一环
ls .mbt-anything/units/<unit>/   # 期望：manifest.json + recording.jsonl
```

若没有录制，先用 `skills/record-fixture` 的流程生成。

## 步骤

1. **生成骨架**

   ```bash
   mkdir -p moonbit-anything/port          # --out 必须已存在；<out>/src 由 bridge 建
   mba bridge <unit> --dir .mbt-anything/units/<unit> --out moonbit-anything/port
   ```

   - 有 IR 时加 `--ir bridge-ir.json`（按真实导出面造桩，推荐）
   - 生成物里**每个桩都是 `raise`**：未实现必须表现为错误，不能默认返回

2. **实现桩**（一次只做一个函数/方法）

   - 只实现当前这一个桩，其余保持 `raise`
   - 不要复制录制里的期望值；需要常量就从**业务语义**推出来源

3. **补一个可执行入口**（bridge 只生成模块，不生成入口，DR-25）

   ```bash
   # 在端口包里写一个 Node 入口（import 编译产物 → 调用桩 → 打印 expect）
   ( cd moonbit-anything/port && moon build --target js --release )
   ```

4. **产出观测**（内建 `replay` 子命令负责执行；有状态录制自动走 JSON 行协议）

   ```bash
   mba replay \
     .mbt-anything/units/<unit>/recording.jsonl \
     --entry moonbit-anything/port/<entry> \
     --out .mbt-anything/units/<unit>/observed.jsonl
   ```

   `ctor`/`method` 录制同样用这一条命令，`replay` 会自动走有状态 JSON 行协议（DR-20…DR-24）。

5. **比对**

   ```bash
   mba diff <unit>
   ```

   - 差异要逐条解释：是本端口的问题，还是归一化不足
   - 见 `skills/review-diff`

6. **裁决**

   ```bash
   mba gate <unit>
   ```

   首行会写"这次没证明什么"。**不要**为了让它变绿而放宽规则。

## 禁止事项

| 禁止 | 原因 |
| --- | --- |
| 把录制值硬编码进端口 | VR-19 会判 `suspected-hardcode` 并让 gate 失败 |
| 忽略错误分支（永远返回成功） | 录制里的 `error` 用例会以 `error-missing` 报出 |
| 用 `known-diffs` 掩盖真实差异 | 每条豁免必须有人署名 + 理由；比例 >20% 会告警 |
| 让端口回退到原程序 | 默认计入 `fail`；`--allow-fallback` 未接线（W42 / CS-53，传入即 `Usage` 2） |
| 删改录制里的 `expect` 或删掉 `error` 用例来消除差异 | 录制必须来自原程序真实运行；删用例/改期望等于伪造证据（RF-35…RF-38；gate 契约校验也会命中） |

## 完成标准

- `gate` 通过，且**首行 `not_proven` 的每一项都能接受**
- `not_proven` 里的"新输入探测"若为"未做"，应在交付说明里写清
