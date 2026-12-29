# 构建与运行（产物、加载方式、失败语义）

> 状态：Approved · 2026-12-22 · 关联 ADR-0008（M1 纯文件 IO + 宿主驱动）

## 1. 构建命令（唯一权威版本）

| 目的 | 命令 |
| --- | --- |
| 类型检查 | `moon check --target js` / `moon check --target native` |
| 端口产物（js） | `moon build --target js --release` |
| 端口产物（native） | `moon build --target native --release` |
| 工具本体 | `moon build --target native --release` |
| 全后端 | `moon build --target all --release` |
| 打包核验 | `moon bundle --all` |

| 规则 | 内容 |
| --- | --- |
| BR-01 | `gate` 调用构建时必须带 `--release`（避免 debug 运行时行为差异影响比对） |
| BR-02 | 构建目录固定 `_build/`，不使用 `--target-dir` 重定向（否则产物路径不可预测） |
| BR-03 | 在报告中记录实际执行的命令行全文（可复现） |

## 2. 产物路径与加载方式

> **本机实测修正（S-30）**：普通**库包**在 `moon build --target js --release` 下只产出
> `_build/js/release/build/<module>/<pkg>/<pkg>.core` 与 `<pkg>.mi`，**不产 `.js`**；
> native 同理只产 `.core`/`.obj`，不产可执行文件。要得到 `.js`/可执行产物，必须是
> 可执行包或 `foreign_library` 包 —— 而本机 `moon.pkg` **拒绝 `pkgtype` 与 `is_main` 键**（`Unexpected key`）。
> 因此下表是"目标形态"，标注了本机验证状态。
>
> **W229 实测（2026-12-25）**：仓库根执行 `moon build --target js --release` 产出 `_build/js/release/build/cmd/moonbit-anything/moonbit-anything.js`（以及 `.d.ts`/`.mi`/`.core`；可执行包 `.d.ts` 无导出符号，仅 `import type * as MoonBit from "./moonbit.d.ts";`）；`moon build --target native --release` 产出 `_build/native/release/build/cmd/moonbit-anything/moonbit-anything.exe` 及 `examples/from-tests/port/port.exe`、`examples/http-crud/port/port.exe`、`examples/js-semantics/port/port.exe`；普通库包仍只产 `.core`/`.mi`。**W235 复核（2026-12-25，`moon 0.1.20261218`）**：`pkgtype(kind: "foreign_library")` 本机已可用，配合 `#export_name` 的 `moon build --target js --release` 产出 `<pkg>.js`（ESM `export { … as add }`）与带签名 `<pkg>.d.ts`（S-62）；`bridge` 生成物暂仍按普通库包输出（未切换）[CS-221]。

| 后端 | 目标产物（相对 `_build/`） | 本机状态 | 加载方式 |
| --- | --- | --- | --- |
| `js` | `js/release/build/<cmd-path>/<pkg>.js`（ESM/CJS 依 `link.js.format`；库包只出 `.core`/`.mi`） | **已实测（W229：可执行包 `cmd/moonbit-anything` 产出 `.js`；`.d.ts` 无导出符号；W235：`foreign_library` + `#export_name` 产出 ESM `src.js` 与带签名 `.d.ts`，S-62）** | Node `import()` / `require()`；导出名由 `#export_name` 决定 [S-05] |
| `native` | `native/release/build/<cmd-path>/<pkg>.exe`（Windows）或同名可执行 | **已实测（W229：可执行包及 `examples/*/port` 均产出 `.exe`）** | 作为子进程运行（ADR-0008：由宿主驱动脚本执行） |
| `wasm-gc` | `wasm-gc/release/build/<module>/<pkg>/<pkg>.wasm` | `moon runwasm <pkg>` 或 Node + WebAssembly（v0.2 实验） |

| 规则 | 内容 |
| --- | --- |
| BR-04 | 产物路径必须由 `moon build` 的输出解析得到，**不得硬编码**（路径随包名变化） |
| BR-05 | js 产物加载前必须确认导出的符号集合与 `bridge-ir.json` 一致；缺失即 `error`（`kind=missing`） |
| BR-06 | native 产物执行前必须校验文件存在与可执行位；不存在即 `Toolchain` 错误（退出码 3） |
| BR-07 | wasm-gc 在 v0.1 返回"未实现"（退出码 2）；v0.2 起才允许 |
| BR-18 | 在支持 `pkgtype` 的工具链上，端口包必须是 `foreign_library`（js）或可执行包（native）才能产出可加载文件；`gate` 发现产物缺失时按 BR-06 报 `Toolchain` |
| BR-19 | 工具链若拒绝 `pkgtype`/`is_main`，`bridge` 必须降级为"生成可执行 main 包"路线，并给出明确提示；W235 复核（0.1.20261218）工具链已支持 `pkgtype(kind: "foreign_library")`，但 `bridge` 生成物仍按最小库包输出（未切换）[CS-221] |

## 3. 宿主驱动协议（ADR-0008）

```
record:  原程序 ──replay 子命令──> observed-original.jsonl  ──> 转成 recording.jsonl
replay:  端口产物 ──replay 子命令──> observed-port.jsonl    ──> diff 消费
```

> 2026-12-25（ADR-0010 / IP-06）：驱动已是 CLI 内建 `replay` 子命令（native），旧 `driver.mjs` 已删除；BR-08 由内建实现取代。

| 规则 | 内容 |
| --- | --- |
| BR-08 | ~~驱动脚本由 `record`/`bridge` 生成，命名固定 `driver.mjs`（JS 源）或 `driver.sh`（其他）~~ → 2026-12-25 起由 CLI 内建 `replay` 子命令取代（ADR-0010），不再生成脚本 |
| BR-09 | 驱动必须支持 `--in <input-set> --out <observed>` 两个参数，且**只做执行与观测**，不做判定 |
| BR-10 | 驱动输出的每行必须是 `recording-format.md` 中 `expect` 的等价结构 + `id`；不得自创字段 |
| BR-11 | 驱动遇到超时/崩溃必须写 `{"id":"cNNNN","error":{"kind":"timeout"|"crash","detail":"..."}}`，不得静默跳过 |
| BR-12 | 驱动脚本必须可重复执行且幂等（同一输入两次运行产生相同 observed，时间/随机由 `pins` 控制） |

## 4. 构建/执行失败语义

| 情形 | `verdict` | 退出码 | 报告字段 |
| --- | --- | --- | --- |
| `moon build` 编译失败 | `fail` | 1 | `diffs[]` 追加 `kind=build`，附编译器首条错误 |
| `moon test` 断言失败 | `fail` | 1 | `kind=build` + 失败用例名 |
| `moon` 不存在/超时 | `error` | 3 | `error.code=moon-unavailable` |
| ~~驱动脚本不存在~~ | — | — | 已随 `driver.mjs` 删除（ADR-0010）；内建 `replay` 缺录制/入口/观测按 ER-04（`NotFound`/`Io`/`InvalidFormat`） |
| ~~驱动非零退出且无 observed~~ | — | — | 已随 `driver.mjs` 删除（ADR-0010）；内建回放子进程超时/失败按 DR 语义写入 observed（`timeout`/`spawn-failed` 等）或 `Toolchain` 3 |
| 产物缺失 | `error` | 3 | `error.code=artifact-missing` |

| 规则 | 内容 |
| --- | --- |
| BR-13 | 上述映射必须与 `verdict-rules.md` VR-30 一致；实现里不得另立退出码 |
| BR-14 | 构建失败时仍必须输出 `not_proven`（写明"未执行回放"），不得因早退而省略 |

## 5. 环境前置与自检（M1 必需，不新增 `doctor` 命令）

| 项 | 要求 | 检查方式 |
| --- | --- | --- |
| `moon` | ≥ 本文件验证版本（最初 `0.1.20260703`；2026-12-25 复核 `0.1.20261207` [S-34]，同日后续复核 `0.1.20261218` [S-50][S-62]） | `moon version --all` |
| `node`（js 目标 / js 入口端口） | ≥ 18，推荐 22 | `node --version` |
| 依赖 | `moon.mod` 锁定版本；同仓组件走 `moon.work` | `moon tree` |
| 网络 | 默认离线；首次安装依赖需可达 mooncakes.io | 失败时的错误文案见下 |

| 规则 | 内容 |
| --- | --- |
| BR-15 | 版本不满足时返回 `Toolchain`（退出码 3），消息必须含"期望 ≥ X，实际 Y" |
| BR-16 | 依赖安装失败（registry 不可达/超时）必须输出可操作文案：`依赖获取失败：无法访问 mooncakes.io。可尝试 1) 设置代理 2) 使用预置的 ~/.moon 缓存 3) 参考 docs/03-spec/environment.md` |
| BR-17 | `info --json` 必须包含 `moon` 与 `node` 的实际版本（作为最小自检，不新增 `doctor` 命令） |

## 6. 待补（M1 第一个 PR 前）

- [x] 已用真实包名实测（W229）：`moon build --target js --release` 的 `Artifacts:` 给出 `_build/js/release/build/cmd/moonbit-anything/moonbit-anything.js`（可执行包无 JS 导出符号，`.d.ts` 仅 `import type`）；`--target native --release` 给出 `_build/native/release/build/cmd/moonbit-anything/moonbit-anything.exe` 及 `examples/*/port/port.exe`；库包只出 `.core`/`.mi`（见 §2 实测注记）
- [x] ~~`driver.mjs` 的最小模板~~ → 已由内建 `replay` 子命令取代（ADR-0010 / IP-06）
