# text

演示 `bridge --ir`：从 TS 导出面生成端口骨架。

```bash
node bridge/extract-ir.mjs --entry examples/text/text.ts --unit text --out ir.json
mkdir -p port/src
moon run --target native cmd/moonbit-anything -- bridge text --ir ir.json --out port
cd port && moon check --target js
```

生成物中 `slugify(input : String)`、`add(a : Double, b : Double)` 对应源文件的真实导出，
未实现前一律 `raise`（BG-07）。

## 未推断类型

`untyped.ts` 里有一个无注解的箭头函数，`bridge --ir` 会在输出目录写 `UNTYPED.md`：

```bash
node bridge/extract-ir.mjs --entry examples/text/untyped.ts --unit untyped --out /tmp/u-ir.json
mkdir -p /tmp/u-port/src
moon run --target native cmd/moonbit-anything -- bridge untyped --ir /tmp/u-ir.json --out /tmp/u-port
cat /tmp/u-port/UNTYPED.md
```
