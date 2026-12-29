# 日志

> 状态：Approved · 2026-12-25

“记录”一节只追加，不改写旧记录，最新的写在最后。“更正记录”“待定事项”“未验证清单”“待远程验证”是当前状态，可以增删：验证过的从清单里删掉，在记录里写一行。执行者每次开始时读末尾 40 行，所以每条记录要短。

## 记录的格式

会话总结：

```
### 日期 时间 · 执行 · 会话标识
- 完成：编号、编号
- 阻塞：编号（一句话原因）
- 待远程验证：编号：验证什么
- 新登记：编号、编号
- 信号：CONTINUE
```

一行记录，用于 D0 决策、任务完成、评审结论、用到某个 skill 时它改变了什么：

```
- 日期 · 编号 · 做了什么或决定了什么
```

阻塞诊断，三行：

```
- 日期 · 编号 · 阻塞
  - 现象：
  - 试过什么：
  - 建议：
```

## 更正记录

- 2026-12-25 · 无（初始化前无 dev-loop 规划产物）。

## 待定事项

- 2026-12-25 · 暂无需规划侧决策的写法冲突；`docs/04-process/ddr.md` 与 `docs/05-roadmap` 的旧体系保留为历史文档，以本目录 R 为准（AGENTS.md 已加指引）。

## 未验证清单

- 远端 GitHub Actions、`action.yml` composite 与跨 OS `platform-matrix` 未实际运行（HUMAN-QUEUE H-02 人工推送后验证）。
- 子代理独立对抗审查未执行：本环境 subagent worktree fork 超时、directory worker 拒绝模块内路径，已按 review.md 降级为同一会话非独立审查（见 reports/2026-12-25-review.md）；用新会话重跑冷读与审查。
- M3 从零端口真实计时未执行：待 CORE-003 在临时目录实测并写入 README/里程碑。
- 真实 JS/TS 项目的 `bridge --entry` typed/untyped 覆盖率未统计：目前只有合成夹具 57% typed（S-63），见 NORTH-STAR 假设 5。

## 待远程验证

- `.github/workflows/ci.yml` 全部步骤与 `action.yml` composite action：本地等价命令已实测，远端未运行。
- `mooncakes.io` 发布与 `moon.mod` namespace/repository 真实性：属人工队列 H-01。

## 记录

- 2026-12-25 · 初始化完成。分支 dev-loop 从 60b5bbe 创建；基线 fmt --check / check js+native --deny-warn exit 0、moon test js 506/506 native 526/526、trace --root . --check exit 0（接入前 docs=63）；Node v24.18.0、moon 0.1.20261218。
- 2026-12-25 · 规划完成（完整模式，非独立审查）。6 条任务：CORE-001~006（P1×2、P2×3、P3 冻结×1）；对照矩阵 17 个对象，全部有任务或写明为何没有；未验证清单 4 条；人工队列 H-01~H-03。
- 2026-12-25 · 集成 D0：docs/roadmap 下 Markdown 均补“状态：”行并登记到 docs/INDEX.md，保持仓库 trace --root . --check 为 0 dangling；同时在 docs/04-process/traceability.md 复核行更新 docs 统计。
- 2026-12-25 · 收尾校验：`node docs/roadmap/tools/validate.mjs docs/roadmap` 结果 0 问题（执行 22 项、跳过 11 项）；`node docs/roadmap/tools/gate.mjs docs/roadmap --retry` 5 条门禁全通过；`moon run --target native cmd/moonbit-anything -- trace --root . --check` exit 0（docs=78，dangling=0）；已记 skill 反馈 SF-001。

- 2026-12-25 · CORE-001 · 完成：根 LICENSE 替换为 Apache-2.0 全文（11408 字节，保留版权行与许可声明）；验收命令：gate.mjs 5 条全通过；分支 task/CORE-001 合并后删除。

- 2026-12-25 · CORE-003 · 完成：README 增加「从零创建最小端口」小节（record→bridge 可选→端口→replay→diff→gate）；在临时目录 m3-trial 按教程实测约 1.7 分钟 diff 3/3 pass、gate --port exit 0；docs/05-roadmap/milestones.md M3 验收项勾选。

- 2026-12-25 · CORE-002 · 完成：README 事实基线与 action.yml setup-moonbit pin 同步到 0.1.20261218（moonc v1.0.0-rc3）；同根因发现 .github/workflows/ci.yml 仍有 10 处 0.1.20261207 pin（另 11 处为 manifest fixture 的 toolchain 字段，不属 pin），已登记 CORE-007。

- 2026-12-25 · CORE-004 · 完成：为 src/core/proc_capture 与 src/core/harness 各补 README.md（支持后端/公开 API/最小示例/不做什么/Sandbox）与 CHANGELOG.md（0.1.0）。

### 2026-12-25 · 执行 · session 0
- 完成：CORE-001、CORE-003、CORE-002、CORE-004
- 阻塞：无
- 待远程验证：无新增
- 新登记：CORE-007
- 信号：CONTINUE

- 2026-12-25 · CORE-005 · 完成：docs/04-process/traceability.md §3 补充 2026-12-25 trace 权威统计（tests=509/files=89/rules=586/mentioned=394/untraced=192/docs=78）并保留手工基线说明；docs/INDEX.md 第 5 行改为以 trace 静态统计为权威口径。

- 2026-12-25 · CORE-007 · 完成：CI workflow 的 setup-moonbit version 与缓存 key 共 10 处 pin 更新为 0.1.20261218，manifest fixture 中 11 处历史 toolchain 字段保持原样。

### 2026-12-25 · 执行 · session 1
- 完成：CORE-005、CORE-007
- 阻塞：无
- 待远程验证：无新增
- 新登记：无
- 信号：REPLAN
