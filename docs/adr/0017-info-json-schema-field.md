# ADR-0017 `info --json` 增加 `schema` 字段

- 状态：Accepted
- 日期：2026-12-25
- 相关：`cli-surface.md` CS-10 / CS-145、`errors-and-diagnostics.md` ER-15、`info_test.mbt`、IP-140

## 背景

`info --json` 是唯一没有顶层 `schema` 字段的机器可读输出：其余 17 类 CLI JSON 输出（`report@1`、`coverage@1`、`next@1`、`contract-report@1`、`doctor@1`、`scan@1`、`inputs@1`、`selftest@1`、`trace@1`、`fuzz@1`、`drift@1`、`mutation@1`、`bench@1`、`reduction@1`、`replay@1`、`bridge@1`、`record@1`）都在顶层声明 `schema`。CS-10 定义的最小字段集（moon/mbt_any/node/targets_supported/manifest/offline）保留，但机器消费者无法按统一规则识别 `info --json` 的文档类型（§5 schema 索引只能为它单列例外）。

## 备选方案

| 方案 | 说明 | 风险 |
| --- | --- | --- |
| A 保持现状，继续在 §5 索引里单列「无 schema」例外 | 不改输出 | 所有脚本需对 `info` 特判；schema 索引存在例外项 |
| B 用 `schema` 替换某个既有字段 | 输出更短 | 破坏 CS-10 既有字段集与消费者，违反只增不改 |
| C 顶层新增 `schema: "moonbit-anything/info@1"`（只增不改） | 统一识别方式；旧消费者忽略未知字段即可 | 输出多一个字段；文档/测试需同步 |

## 决策

采用 **C**：

- `info_json` 在顶层写入 `"schema": "moonbit-anything/info@1"`（字段顺序在首位），其余 CS-10 字段保持不变；`--json` 输出、`manifest` 摘要、`offline` 语义均不变。
- 这是**新增字段**，符合 CS-06「只增不改」；对现有消费者向后兼容（旧脚本按字段名读取不受影响）。
- 文档同步：`cli-surface.md` §5 schema 索引表新增 `info@1` 行并删除原「无 schema」例外注记；CS-10 补 W140 / CS-145 注记；`status-audit.md` / `traceability.md` / `improvement-plan.md` 登记证据。
- 测试：`info_test.mbt` 既有用例补充 `schema` 断言（不需要新测试函数）。

## 后果

- 正面：所有 `--json` 输出均带 `schema`，机器消费者可统一按 `schema` 分派；§5 索引不再有例外。
- 负面：`info --json` 的字段顺序最前多出 `schema`；若外部脚本以严格字节快照断言 `info --json` 输出需同步更新（仓库内测试只用 `contains` 断言）。
- 不引入新 schema 版本号以外的语义变化；`info` 人读输出不变。

## 失效条件

- 若未来引入 `info@2` 或把 `schema` 改为不同命名（与其他 `@1` schema 约定冲突），需要新 ADR 取代本决策。
- 若 CS-10 字段集发生破坏性变更（非只增），需另立 ADR 并升级 schema 版本。
