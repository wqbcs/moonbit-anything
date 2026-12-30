# 人工队列

> 状态：Approved · 2026-12-25

只放必须由人做的事：D2（不可逆的事，和只有人才持有凭据或权限的事），以及只能在人持有的设备或环境上做的验证（演示机彩排、真机测试）。这里不是把难决定的事推出去的地方。

写进来之前，每一项先回答三个问题：AI 为什么做不了？卡在哪个具体环节？有没有自动化的替代路径？答不出第一个问题的，降为 D1 自己解决。

一件事能拆成“可逆的准备”和“最后一步不可逆的动作”时，准备部分由 AI 做完，这里只留最后那一步，并附上现成的命令或材料。

每一项都不阻塞其他任务：必须写明不依赖它的替代路径。

每项一个固定编号 `H-01`、`H-02`……，用过的不再用、不重排；决策记录和任务卡引用这个编号。要调先后时只调表里的行序，最急的放最上面。

| 编号 | 要做什么 | 第一个 5 分钟动作 | 默认建议 | 不做的后果 | 替代路径 | 解锁的任务 | 为什么 AI 做不了 |
|---|---|---|---|---|---|---|---|
| H-01 | 替换 moon.mod 的占位命名空间与 repository 并发布到 mooncakes.io | 本机已登录 mooncakes；先跑 `moon publish --dry-run`（2026-12-26 实测：本地打包与解包校验 `Check passed`，但被服务端 `403 User mismatch` 拦下——`moon.mod` 的 `name` 与登录账号不一致，且 `repository` 为空有 warning），把 `name` 改成该账号用户名、`repository` 填 GitHub 仓库 URL，再跑一次 dry-run 确认不再 403 | 用已登录的 mooncakes 用户名与 GitHub 仓库 URL 更新 moon.mod（其它字段与依赖不动），按 Semantic Versioning 发布 0.0.1 | 无法在 mooncakes.io 发布，赛事要求的发布记录缺失 | 本地保留可构建可运行的 CLI 与文档，不依赖发布；OSC 规则仅要求具备发布准备 | 无（不阻塞本地任务） | 发布与公开身份是对外不可逆动作，由人决定；本机虽已登录 mooncakes，但用哪个用户名/仓库作为公开身份只有人能定 |
| H-02 | 推送 dev-loop 分支并实际运行一次远端 GitHub Actions 与 action.yml | 先解决前置：2026-12-26 试做发现本机 `git remote` 为空且 `gh auth status` 未登录任何 GitHub 主机——先 `gh auth login` 并 `git remote add origin <仓库 URL>`，再 `git push -u origin dev-loop` 并在 GitHub 观察 workflow 与 composite action | 推送 dev-loop 分支做远端验证，通过后再由人决定是否合并回 main | 远端 CI、action.yml、跨 OS matrix 持续处于未运行状态 | 本地门禁表覆盖 fmt、check、test、trace、validate；等价命令日志留在 docs/04-process/status-audit.md | 无（不阻塞本地任务） | 推送与触发远端对外动作属于 D2，只有人能授权 |
| H-03 | 向 OSC 2026 主办方确认 3 条未规定规则（测试/生成代码 LOC 口径、多仓库、GitLink 与 GitHub 是否二选一） | 打开官网赛事群或报名页向主办方发出三条问题并记录答复 | 按 docs/05-roadmap/contest-fit.md §5 已标注的“官网未规定，需主办方确认”执行，不作为本轮阻塞 | 参赛申报口径可能偏差，但本地开发不受影响 | 使用官网已明确的规则（4~10k 为参考、有效工作量只计 4/29 后新增、申报走 GitLink）；已在 contest-fit 标注 | 无（不阻塞本地任务） | 需要以参赛者身份联系外部主办方并取得答复，AI 不能代替用户对外沟通 |

## 已处理

处理完的条目移到这里，写明处理日期和结果。

- **H-04（2026-12-26，用户明确指示后执行）**：在 `dev-loop` 上先落本账目提交，随后 `git switch main && git merge --ff-only dev-loop` 把 `main` 快进合并到同一提交（`main` 原为 `60b5bbe`）；核对 `git merge-base --is-ancestor af4db18 main` exit 0；在 `main` 上 `node docs/roadmap/tools/gate.mjs docs/roadmap --retry` 5/5 通过；已切回 `dev-loop`。
- **H-02 尝试记录（2026-12-26）**：本机 `git remote -v` 为空、`gh auth status` 未登录任何 GitHub 主机，无法推送；前置步骤（`gh auth login` + `git remote add origin <仓库 URL>`）已写回 H-02 行，仍需人提供远端仓库与登录。
