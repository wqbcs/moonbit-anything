# 评审协议（子智能体评审如何做、如何收口）

> 状态：Approved · 2026-12-22
> 背景：本项目已做两轮子智能体评审（R21 规格一致性、R22 事实来源），各自找出了"人工通读读不出来"的错误。
> 本文件把这套做法固化成可重复的流程，避免下次评审变成走过场。

## 1. 评审角色（固定四种）

| 角色 | 只关心 | 典型产出 |
| --- | --- | --- |
| **R-A 事实审查** | 断言是否有来源、是否与实测一致、是否自相矛盾 | "第 X 行的能力断言只有开发仓证据，没有本机实测" |
| **R-B 规格一致性** | 照文档实现会不会卡住：编号、字段、退出码、ID 对不上 | "`skipped` 字段无任何规则产出" |
| **R-C 可执行性** | 开工还缺什么：目录、错误类型、构建产物、超时策略 | "M1 没有工程目录与错误码表" |
| **R-D 评委视角** | 值与不值：规模、竞争、依赖风险、观感 | "文档多代码少，会被质疑" |

| 规则 | 内容 |
| --- | --- |
| RV-01 | 每次评审只给一个角色，不混角色（混了就得到"什么都提一点"的废话） |
| RV-02 | 评审输入必须包含"已知背景"（例如本机实测结论），否则会重复踩已纠正的坑 |
| RV-03 | 要求产出**文件:行号 + 原文摘录 + 具体改法**，不接受"建议加强一致性"这类无指向意见 |

## 2. 一次评审的执行步骤

1. 选角色 → 写 prompt（含：仓库路径、要读的文件、已知背景、输出格式、条数上限）
2. 后台运行（`background=true`），**不要**同时改它正在读的文件
3. 拿到清单 → 先**复核**再修（评审也会错：R22 提到的"507,234 星"就是评审提出的合理质疑，但数值来自 API，只能标注而不是删除）
4. 修复时同步更新：规格编号、追踪矩阵、`deep-dive-rounds.md` 的轮次行
5. 收口：跑链接检查 + `[S-xx]` 台账核对（见 §4）

## 3. 问题分级与处置

| 级别 | 判定 | 处置 |
| --- | --- | --- |
| 阻断 | 实现者无法决策 / 断言错误 / 自相矛盾 | 当轮必须修，修完复述改法 |
| 重要 | 来源缺失、口径不一致、验收不可测 | 当轮修；若需实测才能定，登记到 `sources.md` 待补 |
| 建议 | 措辞、可读性、可维护性 | 可延后，但要在 `deep-dive-rounds.md` 记一行"已知不修" |

| 规则 | 内容 |
| --- | --- |
| RV-04 | "阻断"不允许挂账超过一轮 |
| RV-05 | 任何"评审说是错、我判断不是错"的分歧，必须写成一句判据（引用来源编号），否则按评审意见改 |
| RV-06 | 评审发现的系统性问题（如"把开发仓当随附库"）必须回填到**所有**受影响文档，而不是只改被点名的那一处 |

## 4. 收口检查（每次评审后必跑）

```bash
# 1) 链接完整性
python - <<'PY'
import os,re,glob
missing=[]
for p in glob.glob('**/*.md',recursive=True):
    for m in re.finditer(r'\]\(([^)#]+\.md)\)',open(p,encoding='utf-8').read()):
        t=os.path.normpath(os.path.join(os.path.dirname(p),m.group(1)))
        if not os.path.exists(t): missing.append((p,m.group(1)))
print('broken',missing)
PY

# 2b) 规格 ID 台账核对：引用的 ID 必须都有定义行
python - <<'PY2'
import re,glob,io,collections
defs=collections.defaultdict(set)
for p in glob.glob('docs/**/*.md',recursive=True):
    for m in re.finditer(r'\|\s*([A-Z]{2,3}-\d{1,3})\s*\|',io.open(p,encoding='utf-8',errors='ignore').read()):
        defs[m.group(1)].add(p)
refs=set()
for p in glob.glob('docs/**/*.md',recursive=True):
    refs|=set(re.findall(r'([A-Z]{2,3}-\d{1,3})',io.open(p,encoding='utf-8',errors='ignore').read()))
print('undefined:',sorted(k for k in refs if k not in defs))
PY2

# 2) [S-xx] 台账核对：正文引用的编号必须都在 sources.md 里
python - <<'PY'
import re,glob,io
led=io.open('docs/00-research/sources.md',encoding='utf-8').read()
have=set(re.findall(r'\| (S-\d+) \|',led)); used=set()
for p in glob.glob('**/*.md',recursive=True):
    used|=set(re.findall(r'\[(S-\d+)\]',io.open(p,encoding='utf-8').read()))
print('missing',sorted(used-have))
PY
```

| 规则 | 内容 |
| --- | --- |
| RV-07 | 两项检查都必须为空才算收口；不为空则视为评审未完成 |
| RV-10 | **写文件一律先写临时文件再 rename**：一次失败的批量重写脚本（先 `open(w)` 截断、后写入报错）把 `deep-dive-rounds.md` 清成 0 字节。文档工程与 driver 的 DR-13 同源纪律 |
| RV-09 | 追加第三项：**规格 ID 台账核对**——正文引用的 `RF-/VR-/MF-/BI-/HA-/ER-/VC-/PM-/BR-/PL-/TS-/IO-/CS-` 编号必须都能在对应规格文件里找到定义行（`| ID |`）。已发生过 `VR-24`/`VR-34` 在修表时被整行删掉的事故 |
| RV-08 | 收口后在 `deep-dive-rounds.md` 追加一行（轮次号、角色、阻断数、修复摘要） |

## 5. 已知的评审盲区（要人工补）

- 评审 agent 不会跑真实构建，**所有"能编译/能跑"的断言仍需本机实测**（`moon check`/`moon test`）。
- 评审 agent 容易把"文档没写"当成"设计缺失"，需人工判断是否属于 PRD 的非目标。
- 评审 agent 对生态包的质量判断只能基于 README 与热度，不能替代试用。

## 6. 历史评审记录

| 轮次 | 角色 | 阻断数 | 主要修复 |
| --- | --- | --- | --- |
| R21 | R-B 规格一致性 | 8 | `manifest-format.md`、VR-28…VR-32、`report@1` 字段、tactic 枚举 |
| R22 | R-A 事实来源 | 10 | 重写能力盘点 §4（开发仓 vs 本机）、S-23/S-27、依赖口径统一 |
| R23 | R-C 可执行性 + R-D 评委 | 见 `deep-dive-rounds.md` | 工程结构、测试策略、workspace、清单格式 |
