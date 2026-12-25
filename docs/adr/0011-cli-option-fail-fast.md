# ADR-0011 CLI 选项面 fail-fast：未实现选项与保留命令一律 Usage 错误

- 状态：Accepted
- 日期：2026-12-25
- 相关：`cli-surface.md` §1/§2/§3、`errors-and-diagnostics.md` ER-01/ER-04、IP-03

## 背景

`cli-surface.md` 定义了大量选项（如 `diff --strict`、`gate --target all`、`record --pin-clock`、`info --json`…）与保留命令（`bench`/`contract`/`app *`）。
但当前实现：

- `parse_args` 把任意 `--key value` 收集进 flags，`main` 只读取少数几个；
- 未读取的选项（`--strict`、`--max-report`、`--root`、`--target`、`--http-proxy`、`--lang`、`--only` 等）**静默忽略**，也不报错；
- 保留命令（`bench` 等）走 `Unknown` → Usage 2（符合规格），但选项面没有同等约束。

这造成"用户以为 `--strict` 生效了、其实没生效"的虚假安全感，与项目核心价值「可信裁决」直接冲突；
也违反 `cli-surface.md` §3 已写明的"保留项调用返回退出码 2 并提示未实现"的精神。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A 维持静默忽略 | 兼容一切命令行 | 用户被欺骗；错误行为不可发现 |
| B 立刻实现全部选项 | 符合文档表面 | 工期不可控；部分选项（`--http-proxy` 等）依赖未验证能力 |
| C 选项白名单 + fail-fast：未实现/未知选项直接 `Usage`（exit 2）并打印选项名 | 诚实、可发现、可渐进扩容 | 依赖未实现选项的脚本会立刻失败（无已知用户；错误信息可指引） |
| D 打印警告后继续（fail-open） | 不破坏调用 | 警告进 stderr 常被忽略；仍产生虚假安全感 |

## 决策

采用 **C**：

- 在后端纯函数层增加 `validate_flags(parsed)`：每个子命令维护**已实现选项白名单**；
- 未知/未实现的选项 → `Usage` 错误（ER-04：退出码 2），消息包含选项名（如 `未实现的选项: --strict`）；
- 白名单随实现扩容（IP-09），扩容必须同提交更新 `cli-surface.md` 与测试；
- 新增规则写入 `cli-surface.md` CS-17 与 `errors-and-diagnostics.md` ER-14；
- 保留命令维持现有 `Unknown` → Usage 2 行为。

## 理由

- 失败要早、要清楚：用户花时间调一个不存在的开关比直接报错更贵；
- 白名单把"实现状态"变成可测试的契约，避免文档与实现继续漂移；
- 错误消息给出选项名与文档指引，修复成本最低。

## 后果

- 正面：CLI 行为与 `cli-surface.md` 的"实现状态"声明一致；测试可以逐命令枚举白名单。
- 负面：任何依赖被忽略选项的自动化脚本会立即失败；`info --json` 等规格选项在实现前会明确报错（这也是现状的真实反映）。
- 约束：后续每实现一个选项，必须同时：接线 → 加测试 → 加入白名单 → 更新 `cli-surface.md` 实现状态段。

## 失效条件

- 若 `cli-surface.md` 未来允许"兼容忽略未知选项"模式（如 `--compat-ignore-unknown`），需另立 ADR；
- 若某选项只能以 no-op 形式保留（例如为外部工具兼容），必须在规格里显式记录并测试其 no-op 语义，而不是静默。
