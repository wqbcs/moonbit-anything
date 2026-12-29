# 评审提示词（非独立降级备份）

> 状态：Approved · 2026-12-25

本文件保存本轮规划对抗审查的角色提示词，供以后在具备新会话或子代理环境时重跑。

## 角色一：怀疑论的产品经理

只读 `docs/roadmap/NORTH-STAR.md`、`docs/roadmap/BACKLOG.json`、`docs/roadmap/lanes/CORE.md`、`docs/roadmap/MATRIX.md`，回答：哪些任务该砍或推迟；最危险且未验证的假设；哪些是低价值打磨；有没有任务答不出“删掉它用户会失去什么”；有没有把无证据的话当事实或任务。

## 角色二：红队

只读 `docs/roadmap/CONFIG.md`、`docs/roadmap/BACKLOG.json`、`docs/roadmap/lanes/CORE.md`、`docs/roadmap/EXECUTOR-PROMPT.md`，找：没写出来的依赖与排序错误；迁移与回滚；数据丢失路径；供应链与隐私；执行协议漏洞（并发认领、基线不通过、工作区不干净、任务卡与事实不符、人工队列误当可做）。

## 角色三：冷读的执行者

第一段只给随机 10 张以内任务卡（本仓库共 6 张），让评审者复述范围与验证方式、指出歧义、指出“能通过验收却没解决问题”的做法。第二段只给 `docs/roadmap/EXECUTOR-PROMPT.md` 和仓库，让评审者写出：会选哪条任务和原因、认领动作、前五步、会跑哪些门禁命令、遇到 D2/基线失败/未提交改动时怎么处理。结果与设计对照，不一致即提示词漏洞。
