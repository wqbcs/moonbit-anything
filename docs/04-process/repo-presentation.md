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
2. **徽章行**（≤4 枚）—— `ci`（动态，指向 `.github/workflows/ci.yml`）、`license`、`moon`、`docs`。
3. **定位句** —— 一句"做什么"，紧跟一句"为什么非用不可"（跨语言重写最怕行为悄悄变了）。
4. **出处声明** —— 方法论参考 `rust-anything`、代码独立实现、`NOTICE` 链接。压到两行内。
5. **现在能跑到什么程度** —— 阶段一句话 + 测试数字 + 证据链接，三条以内。
6. **30 秒跑一次** —— 真实命令与真实输出（`diff` pass / `diff` fail / `contract`），这是全 README 最有说服力的资产。
7. **闭环图与阶段表** —— `record → port → replay → diff → gate`，图用 Mermaid（文字可控、跟随主题），表补"产出物"。
8. **折叠区** —— 带 W / CS 编号的完整能力清单，写给追踪进度的读者，不再占用首屏。
9. 之后才是：从零创建端口、与既有项目的关系、文档地图、事实基线、非目标、许可。

## 3. 资产清单

| 文件 | 规格 | 用途 | 生成方式 |
| --- | --- | --- | --- |
| `docs/assets/hero.svg` | 1500×500（3:1） | README 首屏，`<img>` 引用 | 手写 SVG：文字用 `<text>`、几何用 `<rect>`/`<path>`，无位图、无生成文字 |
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
- 徽章经 GitHub camo 加载：本机直连 `github.com` 与 `img.shields.io` 均超时（`api.github.com` 可用），因此徽章只在 GitHub 页面侧可见，本地预览必然显示 alt 文本。
- CI 徽章当前为 `failing`：`fmt` / `check-test` / `platform-*` 全绿，仅 `cli-e2e` 失败；徽章如实反映，不替换成静态图。
