# 卡点与风险登记册

> 状态：Approved · 快照：2026-12-22
> 每条风险含：现象 / 影响 / 缓解 / 触发信号 / 对应里程碑
> 能力证据见 `moonbit-capability-audit.md`

## A. 硬卡点（不解决则项目不成立）

### R-01 绑定层缺失（最高优先）
- **现象**：MoonBit native 只产出静态库 `.a/.lib`，无 `.so/.dll`；无 PyO3 / napi 等价物 [S-05]。
- **影响**：无法像 rust-anything 那样自动生成"从 Node/Python 调目标语言"的绑定 → `bridge` 与 `contract` 命令缺底座；
  Python 源语言的移植链路基本不可行。
- **缓解**（三次调研后收敛）：
  1. 首版只做 **JS/TS → MoonBit**（js 后端输出 ESM/CJS，Node 直接 `import`）；
  2. 绑定骨架由 `.mbti` 驱动生成（组件 C3），不追求"一条命令出完整绑定"；
  3. Python 侧以**上游 issue**（组件 C8：native 共享库导出）解锁，不在本地造 C shim；
  4. 兜底路径：进程内协议桥（ADR-0003 路径 B），语言无关。
- **触发信号**：M1 结束时若 Node 侧 `import` 调用延迟或内存模型不可接受 → 降级为进程协议桥。
- **相关**：ADR-0003、C3、C8

### R-02 ABI 不稳定
- **现象**：官方明确不保证 ABI 兼容 [S-05]。
- **影响**：绑定产物随工具链版本漂移，CI 上的 gate 会周期性误报/失效。
- **缓解**：绑定产物不入库；每次 gate 现生现用；记录工具链版本并在版本变化时强制重建 + 输出警告；
  `mbti-bindgen` 生成物带"工具链版本指纹"，不匹配即拒绝复用（C3 验收项）。
- **触发信号**：同一 commit 在不同工具链版本上 gate 结果不一致。

### R-03 跨后端语义不一致
- **现象**：整型溢出（wasm trap vs C/JS 回绕）、浮点格式化、Map 迭代顺序、字符串编码（wasm 逐 UTF-16 code unit 打印）[S-05]。
- **影响**：diff 假阳性爆炸，用户失去信任。
- **缓解**：录制文件**必须绑定 target**；diff 只与同 target 的录制比对；归一化规则集中在 `verdict-rules.md` 且可豁免。
- **触发信号**：>20% 的差异条目属于"已知后端差异"。

### R-04 工具本体只能 native
- **现象**：第三方 `moonbitlang/async` 声明全功能仅 Wasm1/native、JS 后端为受限浏览器子集 [S-07]；
  **本机随附 core 无 async，`moon add` 超时** [S-23]，故该限制尚未在本项目环境实测。**W236 对账（2026-12-25）**：有效工具链已含 `core/async`/`diff` [S-34]，CLI 的 js 后端可运行文件型命令（README 的 `moon run --target js ... -- diff hello`）；回放/端口构建仍需 native 子进程能力（js 报 `Toolchain` 3），native 仍是主分发形态。
- **影响**：工具无法自举到 wasm/js；必须为每个 OS 出原生二进制。
- **缓解**：明确支持矩阵（Linux x64 / macOS arm64+x64 / Windows x64）；用 `moon install` + 各平台二进制分发。
- **相关**：ADR-0004

## B. 工程风险

### R-05 MITM / 抓包能力不足
- 只有 CONNECT 代理基础件，无证书生成与 HTTP/2 → 只能"显式代理 + 用户配置"，不做透明劫持。
- 缓解：首版 HTTP 录制要求被测程序支持 `HTTP_PROXY`；不支持则改用 `--inputs` 输入集驱动（ADR-0014：不解析测试源码）。

### R-06 不确定性注入缺失
- 时钟、随机数、PID、并发调度顺序都会导致不可重放。
- 缓解：`record --pin-clock` 只保证我们自己的时间源；被测程序的随机性通过 `--inputs` 显式喂入 + 归一化规则处理。

### R-07 fuzz 底座缺失
- **现象**：~~社区只有 `quickcheck_statemachine`（0★）~~ **修正**：`core/quickcheck` 已提供 `Arbitrary`/`Shrink`/`filter` [S-17]。
- **剩余缺口**：跨进程（对被测程序）的变异输入生成，以及对"端口 vs 原程序"的双侧变异。
- **缓解**：M3 先做"基于录制的变异输入"，复用 `core/quickcheck` 的 shrink；M4 再接外部 fuzzer。

### R-08 形式化验证不可依赖
- `moon prove` 基于 Why3，参数面偏实验（`MOON_PROVE_PRELUDE_OVERRIDE`、`--why3-config`）[S-06]。
- 缓解：只做"可选加分项"，不作为 gate 的必需环节。

## C. 产品与生态风险

### R-09 用户基数小
- `topic:moonbit` 755 仓库、非官方最高 137★ [S-08]。
- 缓解：定位为"MoonBit 生态基础设施 + 赛事作品"，不承诺商业收入；触达面靠 npm 外壳 + 单文件二进制。

### R-10 反造假成本
- 参照：自动端口曾把 35 个录制值硬编码；植入捷径通过 4,308 项检查直到 504 条新输入才被抓 [S-01]。
- 缓解：`selftest` 与"变异输入探测"进 M2 门槛，晚于此不算完成。

### R-11 "值不值得移植"评估缺数据
- rust-anything Pro 用 32 个真实端口样本估 token 成本 [S-01]。
- 缓解：首版不提供该功能，只在文档里承诺"数据足够后再做"。

### R-12 事实漂移
- MoonBit 迭代快（v0.10.x 期仍有后端默认值变更）。
- 缓解：`sources.md` 每条带抓取日期；超过 60 天的能力断言使用前必须复核；文档状态从 `Implemented` 回退到 `Review`。

### R-13 生态已有相邻组件导致的定位风险（R8 暴露）
- **现象**：`moonbitstack/moontest` 已提供"四维差分仲裁 + 归一化器 + 假时钟 + TAP/JUnit/CTRF/SARIF"，`chenqi-arch` 已做 HTTP 录制回放，
  `weopqrst/mooncassette` 已做 cassette [S-16]。
- **影响**：外部观感是"重复造轮子"；也可能被要求并入既有项目。
- **缓解**：
  1. 文档与 README 首段明确边界：**语言内验证 vs 跨语言端口验证**（见 `differential-testing-method.md` §7）；
  2. 报告格式向既有生态靠拢（C5：输出 JUnit/TAP/SARIF），降低互操作摩擦；
  3. 若 `moontest` 愿意承载跨语言部分，优先贡献而非另起（章程 §4 上游优先）。
- **触发信号**：出现第二个 MoonBit 项目声称做"跨语言端口验证"。

### R-14 `core/async` 迁移期 API 变动
- **现象**：`moonbitlang/async` 正在向 `core/async` 迁移（`MIGRATION.md`）[S-18]。
- **影响**：接口可能在小版本内变动，导致 record/replay 层返工。
- **缓解**：harness 只依赖 `process/stdio/fs/socket/http` 这五个稳定面；其余能力通过薄封装隔离（便于替换）。

### R-15 native 二进制分发成本（ADR-0004 的直接代价）
- **现象**：工具只能出 native 二进制，需覆盖 Linux x64 / macOS arm64+x64 / Windows x64；生态无 `cargo-dist` 等价物。
- **影响**：每到发版就要手工矩阵构建 + 三个包管理清单。
- **缓解**：组件 C7 `moon-dist` + `hustcer/setup-moonbit@v1`；先支持 2 个平台（Linux x64 + macOS arm64），Windows 延后到 M3。

### R-16 录制数据的合规风险
- **现象**：录制内容可能包含业务数据与 HTTP 明文。
- **影响**：一旦泄露即为事故；也会阻碍企业采用。
- **缓解**：RF-20…RF-23 的硬闸（`--synthetic` 联动、env 白名单、密钥扫描）+ 组件 C6；仓库内禁止提交真实录制。

### R-17 依赖可得性（本机实测暴露，最高优先级之一）
- **现象**：随附 core **不含** `async` / `diff` / `net`（import 直接失败）；`moon search` 子命令不存在；
  `moon add moonbitlang/async` 因 registry 更新失败超时 [S-23]。
- **现状（2026-12-25 对账，W236）**：有效工具链 `0.1.20261218` 已随附 `core/async`/`diff`（S-34）；冒烟 `moon add moonbitlang/async` 已成功下载 0.22.11（S-54）；本风险降级为"旧工具链/受限网络历史问题"。
- **影响**：任何"直接 import core/async"的架构假设在用户的 stable 工具链上会崩；
  首次安装依赖在受限网络下会卡住。
- **缓解**：
  1. `moon.mod` 显式锁定依赖版本，并在 README 写"验证于 `<moon version>`"；同仓组件用 `moon.work` 工作区，避免依赖注册表 [S-29]；
  2. CI 缓存 `~/.moon`，并对 registry 不可达给出可读错误；
  3. `diff` 能力准备降级路径（生态 `piediff`/`difflib`，或最小逐行实现）；
  4. 所有依赖 core 新包的设计集中在 `platform` 虚拟包后面，替换成本最低。
- **触发信号**：M1 首个 PR 在干净环境（无缓存）安装依赖失败。

### R-20 标准库无文件 IO，CLI 需要平台层（本机实测）
- **现象**：随附 core 无 `fs` / `io` / `process`；`moonbitlang/x` 需从注册表安装（本环境超时，R-17）[S-23]。
- **影响**：`moonbit-anything` 的 CLI 无法只靠标准库读录制文件。
- **缓解**：
  1. 建 `platform` 虚拟包：native 用 C FFI（`extern "C"` + `#borrow`，本机已验证可编译 [S-33]）；js 用 `@js` 导入 Node `fs`；
  2. M1 的端到端验证先在**纯函数层**完成（已达成：`evaluate` 88/88），CLI 后置；
  3. 若 `moonbitlang/x` 可用，优先用它而非自写 FFI。
- **现状（2026-12-25 对账，W236）**：文件 IO 已由工具链 `@fs`/`core/async` 承担；CLI 自有 C FFI 仅 `main.mbt` 的 `_write`/`write`（显式长度 `#borrow(Bytes)+len`，无 C 字符串），不依赖 NUL 结尾的 `puts` 探针；该未验证项按已解除记录。

### R-18 Windows 进程语义差异
- **现象**：`core/async/process` 的示例测试显式标注 `not(platform="windows")` [S-18]。
- **影响**：record/replay 在 Windows 上可能缺少管道/信号/退出码细节。
- **缓解**：M1 只在 Linux/macOS 声明支持；Windows 需单独验证后再进支持矩阵（`cli-surface.md` 已写平台）。
- **现状（2026-12-25 对账，W236）**：Windows x64 上 `moon test --target native` 526/526、`--target js` 506/506；`proc_capture_test`/`harness/replay_test` 覆盖子进程管道与超时；CI 含跨 OS `platform-matrix` job（远端未运行）；Windows 已纳入支持矩阵。

### R-19 比赛规模与交付压力
- **现象**：M0 时只有文档、0 行代码；比赛参考规模 4k–10k 有效行，且 ≤10 commits 属高风险 [S-24]。
- **现状（2026-12-25 对账，W236）**：`.mbt` 源码 27,548 行 + 测试 15,066 行（S-60）、js 506/526、9 个样例、CI 落地、已 `git init` 且按意图提交（提交数远超 10，见 contest-fit §1/§2）；规模与提交历史风险已解除。
- **影响**：若按比赛提交，当前状态不可交付。
- **缓解**：M0.5 立即 `git init` + 许可 + CI；M1 拆成可提交小步；规模估算见 `05-roadmap/contest-fit.md` §3。
