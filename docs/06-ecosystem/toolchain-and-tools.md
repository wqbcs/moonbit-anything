# 工具链与工具清单（含用法）

> 状态：Approved · 快照：2026-12-22 · 本机工具链：`moon 0.1.20260703 (6fbf8c3 2026-07-03)` [S-15]（2026-12-25 复核：`moon 0.1.20261207` [S-34]；最新复核：`moon 0.1.20261218` / `moonc v1.0.0-rc3`，[S-50][S-62]）
> 只列"本项目会用到的"，每条给出可直接复制的用法。

## 1. 构建与检查

```bash
moon check                      # 类型检查，不产对象文件
moon check --target js          # 单后端检查
moon build --target native --release
moon build --target all         # 一次构建全部后端（wasm/wasm-gc/js/native/llvm）
moon bundle --all               # 全 target 打包（本机实测有 --all）
moon runwasm <pkg> [args]       # 直接跑 wasm / 预构建 wasm 包；--experimental-policy 传 moonrun TOML
moon fmt                        # 格式化（贡献前必须跑）
```

要点：
- `--target` 合法值 `wasm / wasm-gc / js / native / llvm / all` [S-15]
- `-d/--deny-warn` 把警告当错误；`--output-json` 便于工具解析
- native 的编译器可配：`options(link: { "native": { "cc": ..., "cc-flags": ..., "cc-link-flags": ... } })` [S-19]（注意是 `link.native.*` 嵌套键）

## 2. 测试

```bash
moon test --target js           # 指定后端跑测试
moon test -j 4                  # 限制并发可执行文件数
moon test --no-parallelize      # 串行（排查顺序相关问题时用）
moon test --build-only          # 只构建测试
moon test -u                    # 更新快照（本机实测可用）
moon test --test-failure-json   # 失败信息以 JSON 输出（CI 解析用）
# moon testcli：本机 `moon -h` 无此子命令；mooncram 需作为独立工具另行验证
moon coverage analyze           # 覆盖率分析
moon coverage report            # 出报告
```

- 快照测试：`inspect(value, content="...")`，快照落在 `__snapshot__/` [S-17]
- 属性测试：`@quickcheck.check(f)`，类型需实现 `Arbitrary + Shrink + Debug` [S-17]

## 3. 接口与文档

```bash
moon info                       # 生成 pkg.generated.mbti（本项目 contract 的契约来源）
moon doc                        # 生成文档
moon explain E1234              # 解释诊断码
```

## 4. 依赖与发布

```bash
moon add <user>/<pkg>
moon tree                       # 依赖树
# 注册表检索：本机无 `moon search` 子命令（实测），改用
curl -s "https://mooncakes.io/api/v0/search?kw=diff"
moon publish                    # 发布到 mooncakes.io
moon package                    # 打包
moon install                    # 全局安装二进制包（本项目的主分发方式）
moon version --all              # 输出全部版本信息（CI 记录用）
```

## 5. 包配置里跟本项目直接相关的字段 [S-19]

> 清单格式：**只接受新格式** `moon.mod` / `moon.pkg`；`moon.mod.json` 不再被普通命令接受，用 `moon fmt` 迁移 [S-29]。
> 多包同仓开发用 `moon.work` 的 `members`（本地依赖只认工作区，`@version` 被忽略）[S-29]。

```moonbit
// moon.pkg
pkgtype(kind: "foreign_library")     // bridge 产物需要导出符号
supported_targets = "+js+wasm-gc"     // target-set 表达式（不是数组）
targets = { "native": ["platform_native.mbt"], "js": ["platform_js.mbt"] }  // 按后端选文件
virtual(has_default: true)            // 平台抽象：声明可替换的虚拟包
virtual(implement: "path/to/iface")   // 提供实现
options(overrides: ["pkg/impl"])      // 覆盖默认实现（测试替身用这个）
```

实测补充（S-30/S-31）：
- 本机 `0.1.20260703` 的 `moon.pkg` **不接受 `pkgtype` 与 `is_main` 键**（`Unexpected key`）；`foreign_library` 导出在本机未验证。**2026-12-25 复核（`0.1.20261207`）：`pkgtype(kind: "executable")` 可编译，`is-main: true` 仍可用但报弃用警告（改用 `pkgtype`）；`foreign_library` 导出仍未验证** [S-34]；**同日后续复核（`0.1.20261218`）：`pkgtype(kind: "foreign_library")` + `#export_name` 在 js 后端实测通过（产出 ESM `src.js` 与带签名 `src.d.ts`），native 静态库仍未实测** [S-62]。
- 有效工具链（当前 `0.1.20261218`；2026-12-25 复核 `0.1.20261207` 时同一位置 [S-34]）的核心库在 `<SeekMoon>/toolchains/moonbit/windows-x64/lib/core`（77 包，含 `async` / `diff` / `path` / `lexbuf` / `compress`），**不是** `~/.moon/lib/core`（70 包旧副本）[S-34]；`core/async/fs`、`process` 用 `#cfg(any(target="native", target="wasm"))` 门控，js 目标缺这些 API。
- 条件导入用**多个 `import { ... }` 块 + `for "test"` 后缀**（标准库自身就是这样写的，如 `core/quickcheck/moon.pkg`），
  测试依赖不会进入生产构建。
- 纯库包 `moon build --target js --release` 只产 `.core`/`.mi`，要产 `.js` 需要可执行包或 `foreign_library`（`0.1.20261218` 起 `pkgtype(kind: "foreign_library")` + `#export_name` 在 js 后端可用，[S-62]）。
- **标准库 API 跨世代**：`String::starts_with` 在 CI 用的 `latest` 上已 deprecated（建议 `has_prefix`），而本机 `0.1.20261218` 只认 `starts_with`、没有 `has_prefix` → 要两边都能 `--deny-warn` 编译时用 `contains`（W238 / [S-66]）。

说明：`virtual` + `overrides` 是本项目做**平台抽象 / 测试替身**的官方机制，比条件编译更干净。
`moontest` 等生态包也依赖 `for "test"` 的条件导入把测试代码挡在生产构建之外。

## 6. 库依赖（本项目直接用）

| 用途 | 依赖 |
| --- | --- |
| 进程/文件/网络 | `moonbitlang/core/async`（process/fs/http/tls/socket/shell/stdio/signal） |
| CLI 解析 | `moonbitlang/core/argparse` |
| 文本差异 | `moonbitlang/core/diff`（Myers/patience + hunk + unified 渲染） |
| 属性/变异输入 | `moonbitlang/core/quickcheck` |
| 覆盖率 | `moonbitlang/core/coverage` |
| JSON | `moonbitlang/core/json`；结构化 diff 用 `tiye/recollect`；patch 用 `Xu107-hhh/moonbit-jsonpatch` |
| schema 校验 | `Omochice/schema`（类型派生 JSON Schema） |
| MoonBit AST（反造假） | `moonbitlang/parser` |
| JS 解析（bridge 可选路径） | `moonbit-community/tree-sitter-javascript` |

## 7. CI 与分发

```yaml
# .github/workflows/ci.yml 片段
- uses: hustcer/setup-moonbit@v1
- run: moon version --all
- run: moon check --target js
- run: moon test --target js
- run: moon build --target native --release
```

其它分发件：`chawyehsu/moonup`（多版本管理）、`moonbit-community/moonbit-overlay`（nix 复现构建）、
`moon package` + `moon publish`（mooncakes）、`moon install`（终端用户）。

## 8. 对标项目用到而我们也要的工程件

| 件 | 对标做法 [S-20] | 我们的落地 |
| --- | --- | --- |
| CI Action | 仓库自带 `action.yml` | W60：根目录 `action.yml`（composite：`setup-moonbit@v1` 0.1.20261218 → `moon build --target native --release` → 以 `inputs.args` 调用 CLI；W60 初版钉 0.1.20261207，CORE-002 升到 0.1.20261218；远端未验证） |
| Agent 插件 | `.agents/plugins/marketplace.json`、`.mcp.json`、`CLAUDE.md` | M3：MCP server + 插件清单 |
| 样例库 | `demo/fixtures/<lang>-rs/`（含 cases + port + 说明） | M1：`examples/<unit>/`（含 recording + 端口 + README） |
| 决策记录 | `DECISIONS.md` 表格 | 我们已用 ADR（更重，但可逐条引用） |
| 贡献者卡片 | `.github/contributor-cards/` | 可选，M5 |

## 9. 明确不用的工具

| 工具 | 不用原因 |
| --- | --- |
| LLVM 后端 | 实验且不支持 FFI [S-05] |
| `moon prove`（Why3） | 实验性参数面，仅作 M5 可选加分项（R-08） |
| 自建 C shim → `.so` | 成本高、ABI 无保证（ADR-0003） |
