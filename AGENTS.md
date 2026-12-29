# AGENTS.md — 本仓库的工作规则

面向任何在此仓库工作的 coding agent（含人类协作者）。本文件优先级高于个人偏好。

## 1. 文档驱动开发（强制）

- **先文档，后代码。** 任何新增/变更的实现，必须先在 `docs/` 落对应规格（PRD 条目 / 规格文件 / ADR），
  再改代码。没有对应文档的代码提交一律视为未完成。
- 规格变更与代码变更**同一次提交内**同步更新，不允许"代码先行、文档后补"跨提交存在。
- 实现与文档冲突时，**以文档为准**，除非先改文档（改文档需要写明理由与影响面）。

## 2. 事实纪律

- 任何关于 MoonBit 工具链 / FFI / 后端 / 生态版本能力的断言，必须：
  1. 在 `docs/00-research/sources.md` 登记来源链接与抓取日期；
  2. 在正文里标注 `[S-xx]` 引用编号。
- 拿不准的能力一律写"未验证"，**不得**用推测语气写成事实。
- 声称"MoonBit 支持 X"之前，必须先跑 `moon -h` / `moon <sub> -h` 或查官方文档确认。

## 3. 决策留痕

- 影响架构、对外契约、数据格式、依赖选择的决定 → 写 ADR（`docs/adr/NNNN-title.md`），
  包含：背景 / 备选方案 / 决策 / 后果 / 失效条件。
- 被推翻的 ADR 不删除，追加 `Status: Superseded by NNNN`。

## 4. 验收门槛（Definition of Done）

一个里程碑或特性"完成"必须同时满足：

- [ ] 对应文档状态改为 `Implemented`，且与实现逐条可对上
- [ ] `docs/03-spec/` 里的可执行规格有对应测试用例（用例 ID 可互查）
- [ ] `moon build --target <声明的后端>` 通过（Phase 1 起）
- [ ] `moon test` 通过；`gate` 自身的 `selftest` 通过
- [ ] `docs/INDEX.md` 同步更新

## 4.1 本地验证命令（M1 起）

```bash
moon fmt --check && moon check --deny-warn --target js && moon check --deny-warn --target native
moon test  --target js && moon test  --target native
moon fmt                       # 格式化；CI 跑 --check
moon run --target native cmd/moonbit-anything -- trace --root . --check   # 文档/规则/测试自检
# 说明：js 端口/回放/CI e2e 需要 node（PATH 可用）；CI 另外跑约 90 条 moon run 端到端断言。
```

文档与代码同时改动时，先跑上面的命令，再更新 `docs/04-process/traceability.md`。

## 5. 代码与文档约定

- 文档语言：中文为主，术语保留英文原词（`record` / `replay` / `gate` / `bridge`）。
- 文件命名：小写 kebab-case；ADR 与规格使用四位编号。
- 不允许在仓库内引入来源不明的二进制或脚本。
- 不提交任何密钥、token、真实用户数据；录制数据仅允许合成数据（见 `docs/03-spec/recording-format.md`）。

## 6. 提交约定

```
docs: <what>        # 仅文档
spec: <what>        # 规格变更（含配套实现）
feat: <what>
fix: <what>
chore: <what>
```

提交信息用祈使句，一次提交一个意图。

本仓库用 dev-loop 管理开发任务。要推进项目时，读 docs/roadmap/EXECUTOR-PROMPT.md 并照做。
