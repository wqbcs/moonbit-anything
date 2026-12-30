# 合回报告 · 2026-12-26

> 状态：Approved · 2026-12-26

1. 结论：**可以合**，没有阻断项；`dev-loop` 比 `main` 多 63 个提交，`main` 分叉后没有新提交，可直接快进。合并与推送是 D2，由人做（见 `HUMAN-QUEUE.md` H-04）。
2. 合并方式：**快进（`--ff-only`）**，预演无冲突。`main` 目前没有检出在任何工作目录里，先检出它再合并（在要用来装 `main` 的工作目录里运行）：

   ```bash
   git switch main
   git merge --ff-only dev-loop
   ```

3. 阻断项：**无**。`node docs/roadmap/tools/merge-check.mjs docs/roadmap` 的输出：
   - 注意：信号是 `REPLAN`（本轮规划已处理，见第 4 条）；
   - 信息：有东西可合（63 个提交）、可快进、`main` 未检出在任何工作目录、整套门禁与 `last_good`（`33e144e`）一致、改动规模 39 files changed（±630/−105）、删除文件 0 个。
4. 注意项：
   - 未修的 P0：0（CORE-014 已修并合入）；未修的 P1：0（CORE-016 已修并合入）；P3 冻结 1 条（CORE-006，触发条件未满足）。
   - 信号 `REPLAN` 的原因：执行侧 session 8 收尾时待做 0 条；本轮规划做了合回检查并登记 CORE-017，下次从 CORE-017 开始。
   - 没合进来的任务分支：无（`task/CORE-015`、`task/CORE-016` 已合入并删除；无残留认领目录 `.claims`）。
   - 仍未做的外部动作：H-01（`moon.mod` 命名空间与发布）、H-02（推送并跑远端 CI / action.yml）、H-03（OSC 2026 规则确认）、H-04（本次合回）。
5. 这次合回带进主分支的东西：
   - **CORE 泳道完成 15 条**（CORE-001~005、CORE-007~016；CORE-006 冻结）：LICENSE 换 Apache-2.0 全文；README 从零端口教程与 M3 实测计时；proc_capture/harness 的 README/CHANGELOG；traceability/INDEX 口径；工具链基线对齐 `0.1.20261218`（README、action.yml、CI pin、examples manifest 与 6 个契约）；bridge 覆盖率验证与类型推断修复（CORE-010）；CI 校验规划产物；testing-strategy 的 fixture/selftest/CI 矩阵对齐（CORE-012）；MF-11 探测失败不再报“不一致”（CORE-013）；`scan` 补齐 PEM 各格式私钥头与 GitHub token 前缀（CORE-014，P0）；README 测试计数同步（CORE-015）；原生子进程测试去抖并带诊断（CORE-016）。
   - 改动规模（规划目录以外）：39 files changed, 630 insertions(+), 105 deletions(-)，删除文件 0 个；规划目录 `docs/roadmap`：25 files changed, 3035 insertions(+)（`merge-check` 时点）。
   - 规划产物随代码一起进主分支（`docs/roadmap/**` 含 17 条任务台账、日志、矩阵与 2 份报告）；本轮又新增本报告与 CORE-017。
   - 测试基线：`moon test --target js` 508/508、`--target native` 528/528；`selftest` 17/17 rejected；`trace --root . --check` exit 0。
6. 合完怎么核对：
   - 主分支包含 `last_good`：`git merge-base --is-ancestor 33e144e main`（应 exit 0；下次规划或检查点开头再确认一次，确认后把 H-04 移到人工队列的“已处理”）。
   - 在 `main` 上跑一次整套门禁：`node docs/roadmap/tools/gate.mjs docs/roadmap --retry`（或逐条 `moon fmt --check`、`moon check --target js --deny-warn`、`moon check --target native --deny-warn`、`moon test --target js`、`moon test --target native`、`moon run --target native cmd/moonbit-anything -- trace --root . --check`、`node docs/roadmap/tools/validate.mjs docs/roadmap`）。
   - 集成分支跟上主分支：快进合并后两边指向同一提交；若人改了合并方式产生新的合并提交，在 `dev-loop` 上 `git merge --ff-only main`，跟不上就记日志并排任务。

> 补记（2026-12-26，追加）：本报告成文时为 63 个提交、`last_good` `33e144e`；之后又合入 CORE-017（`last_good` `608cfca`）与 CORE-018（`last_good` `685a186`），此刻 `git rev-list --count main..dev-loop` = 76，仍可快进、无阻断项；第 6 节的核对命令相应改为 `git merge-base --is-ancestor 685a186 main`。在 `535dadc` 上另做了两项复核：`moon build --target native --release` 与 `moon build --target js --release` 均 exit 0；用 release 二进制（`MBT_ANY_MOON_VERSION=0.1.20261218`）冒烟 `diff hello` exit 0 pass、`diff hello-fail` exit 1 fail、`contract hello` ok (2 file(s))、`selftest --json` all_green=true（17/17 rejected）。

> 再补记（2026-12-26，session 16）：重跑 `merge-check` 发现 1 项阻断——`last_good`（`685a186`）之后改过规划目录以外的文件（`docs/INDEX.md` 的“最后更新”日期）；已按 merge-back 流程在 `af4db18` 跑整套门禁 5/5 通过并把 `last_good` 更新为 `af4db18`，`merge-check` 复跑无阻断项。此刻 `dev-loop` 比 `main` 多 79 个提交（改动规模：规划目录以外 40 files changed、±638/−112、删除文件 0；`docs/roadmap` 26 files、+3231），仍可快进；第 6 节核对命令用 `git merge-base --is-ancestor af4db18 main`。
