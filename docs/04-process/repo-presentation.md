# 仓库展示规范（README 首屏与视觉资产）

状态：Approved（2026-12-31）
适用范围：`README.md` 首屏、`docs/assets/` 下的展示资产、GitHub 社交预览图。
关联：[`../INDEX.md`](../INDEX.md)、[`ddr.md`](ddr.md)

## 1. 为什么单独定这份规范

README 是唯一一个"读者不点第二次"的文档：首屏 10 秒抓不到定位，后面写得再扎实也没人看。
所以首屏的顺序、图的来源、数字的更新点必须固定下来，避免每次改 README 都重新拍脑袋。

设计输入来自一次外部评审（灵光，2026-12-31）：定位要回答"给谁用 / 解决什么痛 / 凭什么信"，
而不是只说"做什么"；视觉资产宁少勿滥，禁止商业落地页式插画。

## 2. 首屏顺序（不改顺序，只改内容）

1. **Hero 图**（`docs/assets/hero.svg`）—— 字标 + 一句中文主张 + `record · port · replay · diff · gate`，右侧为"双路径汇入一个裁决"的示意图。
2. **徽章行**（≤4 枚）—— 按"能不能跑 → 能不能用"两组排：`ci`（动态，指向 `.github/workflows/ci.yml`）→ `moon` → `license` → `docs`。不要用第三组信息把前两组隔断。
3. **定位句** —— 说的是"机制与承诺"，不是"做什么"：`每一步是否等价，由原程序的真实行为裁决，不由作者声明。`「做什么」由 hero 与随后的风险段承担，避免同一主张在首屏出现两遍。
4. **出处声明** —— 方法论参考 `rust-anything`、代码独立实现、`NOTICE` 链接。压到两行内。
5. **现在能跑到什么程度** —— 阶段一句话 + 测试数字 + 证据链接，三条以内。
6. **30 秒跑一次** —— 真实命令与真实输出（`diff` pass / `diff` fail / `contract`），这是全 README 最有说服力的资产。
7. **闭环图与阶段表** —— `record → port → replay → diff → gate`，图用 Mermaid（文字可控、跟随主题），表补"产出物"。
8. **折叠区** —— 带 W / CS 编号的完整能力清单，写给追踪进度的读者，不再占用首屏。
9. 之后才是：从零创建端口、与既有项目的关系、文档地图、事实基线、非目标、许可。

## 3. 资产清单

| 文件 | 规格 | 用途 | 生成方式 |
| --- | --- | --- | --- |
| `docs/assets/hero.svg` | 1500×500（3:1） | README 首屏，`<img>` 引用 | 手写 SVG：文字用 `<text>`、几何用 `<rect>`/`<path>`，无位图、无生成文字。右侧示意图的连线带 `expected` / `observed` 标签，裁决下方并列 `verdict=pass` / `diff=0` 与 `fail · exit 4` |
| `docs/assets/social-preview.png` | 1280×640 | GitHub 仓库社交预览 | 由 `hero.svg` + 页面合成后无头 Chrome 截图（见 §4） |
| `docs/assets/reference/hero-lingguang-2026-12-31.png` | 1600×480 | 设计参考稿留档，**不在任何文档里引用** | 灵光生成（深炭灰 + 蓝图网格 + 双代码块 → 对勾方框） |

原则：

- **图里不放 AI 生成的文字**。所有文字要么是 SVG `<text>`（可控、可 diff、可翻译），要么是真实终端输出，要么是 Mermaid。
- 位图只允许出现在"留档参考"和"社交预览"两处，README 正文一律用 SVG / Mermaid。
- 深色底图是本仓库的视觉基调（`#0b0e13`），阅读主题切换不影响观感；不再额外做浅色版本。

## 4. 可复现的生成与预览命令

```bash
# 1) 把 hero 渲染成 PNG（用于社交预览或对外发送）
chrome --headless=new --hide-scrollbars --window-size=1500,500 \
  --screenshot=docs/assets/.hero.png "file:///$PWD/docs/assets/hero.svg"

# 2) 本地按 GitHub 样式预览 README（自身依赖不入库）
cd /tmp/mdprev && npm i marked github-markdown-css
node render.js   # 读 README.md → preview.html
chrome --headless=new --hide-scrollbars --window-size=1012,2400 \
  --screenshot=/tmp/mdprev/top.png file:///tmp/mdprev/preview.html
```

预览用的渲染器、脚本与截图**一律不入库**；仓库里只留 §3 的资产。

## 5. 更新纪律

- 子命令数量、测试数字、工具链版本任一变化 → `README.md` 的"现在能跑到什么程度"与"事实基线"**同批**更新（与 [ddr.md](ddr.md) 的文档纪律一致）。
- 改 hero 文案时同步改 `hero.svg` 的 `aria-label` 与 README 里 `<img>` 的 alt（alt 就是那句话）。
- 徽章只增不减需评审：每多一枚，首屏噪音就多一分。
- 社交预览图改了要在 GitHub 仓库 Settings → Social preview 手动重新上传（`git` 不承载这个设置）。

## 6. 未验证项

- GitHub 端的实际渲染：Mermaid 与 SVG 在本地预览里分别是代码块/位图，边距与缩放以 GitHub 页面为准，推送后需复核一次。
- 徽章经 GitHub camo 加载：本地无头 Chrome 渲染 README 预览时四枚徽章均能出图（`ci` 显示 `failing`），但 GitHub 页面侧的 camo 缓存与缩放仍需推送后复核一次。
- CI 徽章当前为 `failing`：`fmt` / `check-test` / `platform-*` 全绿，仅 `cli-e2e` 失败；徽章如实反映，不替换成静态图。

## 7. 二轮评审（灵光，2026-12-31）逐条裁定

对第一版落地稿做二次评审后，逐条回源码裁定，采纳 6 条、驳回 1 条：

| 评审意见 | 裁定 | 做了什么 |
| --- | --- | --- |
| hero 底部「首行恒为『未证明：…』」贴边 | 采纳 | 左栏整体上移 10px，底部留白 62px → 74px |
| 右侧示意图重心偏左上、下缘悬空 | 采纳 | 右侧组整体下移 20px，卡片组底边与左栏管线行齐平 |
| 字标 → 主张 → 管线三档间距没递进 | 采纳 | 字标→主张 52px、主张→管线 70px，间距单调递增 |
| 两条连线没标签，汇入被读成"合并" | 采纳 | 连线标 `expected` / `observed`（汇合点的 `diff` 先加后砍，见 §7.1） |
| 示意图写 `diff≈0`，与 gate 的精确 diff=0 冲突 | **驳回** | 图里一直写的是 `diff=0`（`hero.svg` 同名 `<text>`），属评审误读；不改，避免把精确承诺弱化成容差 |
| 裁决只画了通过态 | 采纳（降级实现） | 加 `fail · exit 4`；先写成中文小句，1012px 下糊成一片，改成等宽英文短标 |
| 徽章顺序把"能不能跑"和"能不能用"隔断 | 采纳 | 改成 `ci → moon → license → docs` |
| 定位句与 hero 主张近乎逐字重复 | 采纳 | 定位句换成裁决句「每一步是否等价，由原程序的真实行为裁决，不由作者声明」 |

一条实现约束记在这里：hero 在 GitHub 的实际宽度约 950px，`15px` 的标注缩到约 `9.5px`，属于"读不清但能感觉到"。
所以示意图里的标注只允许**单词级**（`expected` / `observed` / `fail · exit 4`），不允许写句子——写句子就等于放了一行噪声。

### 7.1 三轮复核（同日）

把改完的实拍图再送回同一场评审，只问三点，结论：

- 重心：**过**，卡片组底边与左侧诚实行大致齐平，不必再动。
- 标注：**砍一处** —— 汇合点的 `diff` 是噪声（两条边标了名之后汇合含义自明，且 `diff` 在正下方管线行里已经出现过）。已删除，其余三处保留。
- 定位句：**新句更好** —— 旧句复述「是什么」，新句第一次给出新信息「裁决权在原程序的真实行为、而不在作者」，且可被证伪。

评审另提一条观察：`ci | failing` 与首屏「CLI 已可端到端运行」同屏并置有张力。**有意保留**：
徽章就是诚实信号，不为好看换静态图；`cli-e2e` 的修复在工作流侧推进，不属本规范范围。

## 8. GitHub 侧元信息（About / topics / 社交预览）

这三样**git 不承载**，只在仓库页右侧与 Settings 里生效，所以必须写在这里，改一次抄一次。

### 8.1 About → Description（抄这一行）

```text
Port verification for MoonBit: replay recorded behavior of the original program and gate on diff=0.
```

选它的理由：About 区只有一行，能承载的只有「给谁用 + 凭什么信」。这句把「凭什么信」压成一个可验证的判据（`diff=0`），
而不是形容词。备选（评审给过，未采用）：`Toolchain for porting programs to MoonBit: every step diffed against the original's recorded behavior.`（偏「是什么」）、
`Catch silent behavior changes when porting programs to MoonBit — record, replay, diff, gate.`（偏痛点，管线当信任状）。

### 8.2 About → Topics（8 个，逗号分隔逐条粘贴）

```text
moonbit
porting
verification
differential-testing
record-and-replay
cli
developer-tools
testing
```

前五个是发现路径（语言 / 方法 / 技术），后三个是通用流量词；**不加** `wasm`、`ffi` 这类本仓库只是顺带提及的词。

### 8.3 About → Website

**留空。** 不填仓库自身 URL（右侧已有），不填 README 锚点。唯一例外：`docs/` 将来渲染成 GitHub Pages 时填那个地址——
文档先行的仓库，Pages 就是它的事实官网。

### 8.4 社交预览图

`docs/assets/social-preview.png`（1280×640）需在 Settings → Social preview 手动上传，见 §5 最后一条。

### 8.5 未验证项

- GitHub 对 topics 的数量与字符上限未在本机核实（`docs.github.com` 本机不可达）。当前 8 个、全小写连字符，低于任何常见上限，按保守值给。
- About 区的 description 展示宽窄随窗口变化，右侧栏会截断；上文那句 99 字符，在窄窗口下可能被截在 `and gate on diff=0.` 之前——截断位置以 GitHub 页面为准。



