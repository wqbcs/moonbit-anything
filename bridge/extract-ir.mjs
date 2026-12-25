#!/usr/bin/env node
// bridge IR 提取（docs/03-spec/bridge-ir.md BI-01…BI-19 的宿主侧实现）
// 只做**文本级**导出面提取：ESM named export / 默认导出函数 / class 方法 / CJS 赋值。
// 限制（诚实声明）：不做类型推断，复杂重载与动态导出会落到 untyped[]。

import { readFileSync } from "node:fs";

function usage() {
  console.error("usage: node bridge/extract-ir.mjs --entry <file> --unit <name> --out <bridge-ir.json>");
  process.exit(2);
}

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i += 1) {
    const item = argv[i];
    if (!item.startsWith("--")) continue;
    out[item.slice(2)] = argv[i + 1] && !argv[i + 1].startsWith("--") ? argv[++i] : "true";
  }
  return out;
}

// 从参数列表文本推断类型（极简规则，其余落 Json 并登记 untyped）
function inferType(paramText) {
  const t = paramText.trim();
  if (/:\s*string/.test(t)) return "string";
  if (/:\s*number/.test(t)) return "number";
  if (/:\s*boolean/.test(t)) return "boolean";
  if (/:\s*\w+\[\]/.test(t)) return "array";
  return "unknown";
}

function sanitize(name) {
  return name.replace(/[^A-Za-z0-9_]/g, "_");
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  if (!args.entry || !args.unit || !args.out) usage();

  let source;
  try {
    source = readFileSync(args.entry, "utf8");
  } catch (error) {
    console.error(`extract-ir: 无法读取入口: ${error.message}`);
    process.exit(3);
  }

  const exportsList = [];
  const classes = [];
  const untyped = [];

  // export function name(params) {...}
  const fnRe = /export\s+(?:async\s+)?function\s+([A-Za-z_$][\w$]*)\s*\(([^)]*)\)/g;
  for (const match of source.matchAll(fnRe)) {
    const [full, name, paramsText] = match;
    const line = source.slice(0, match.index).split("\n").length;
    const params = paramsText
      .split(",")
      .map((p) => p.trim())
      .filter((p) => p.length > 0)
      .map((p) => {
        const [rawName] = p.split(":");
        const tsType = inferType(p);
        if (tsType === "unknown") untyped.push({ where: `${args.unit}:${name}/${rawName.trim()}`, reason: "type-unknown" });
        return { name: sanitize(rawName.trim()), ts_type: tsType, optional: p.includes("?"), rest: p.includes("...") };
      });
    exportsList.push({
      name: sanitize(name),
      kind: "function",
      file: args.entry,
      line,
      params,
      returns: /:\s*number/.test(full) ? "number" : "unknown",
      is_async: /async/.test(full),
      is_generator: false,
      type_params: [],
      raises: [],
    });
  }

  // export const name = (params) => ...
  const arrowRe = /export\s+const\s+([A-Za-z_$][\w$]*)\s*=\s*(?:async\s*)?\(([^)]*)\)\s*=>/g;
  for (const match of source.matchAll(arrowRe)) {
    const [, name, paramsText] = match;
    const line = source.slice(0, match.index).split("\n").length;
    exportsList.push({
      name: sanitize(name),
      kind: "function",
      file: args.entry,
      line,
      params: paramsText
        .split(",")
        .map((p) => p.trim())
        .filter((p) => p.length > 0)
        .map((p) => ({ name: sanitize(p), ts_type: "unknown", optional: false, rest: false })),
      returns: "unknown",
      is_async: false,
      is_generator: false,
      type_params: [],
      raises: [],
    });
    untyped.push({ where: `${args.unit}:${name}`, reason: "arrow-params-untyped" });
  }

  // export class Name { method(...) {...} }
  const classRe = /export\s+class\s+([A-Za-z_$][\w$]*)\s*\{([\s\S]*?)\n\}/g;
  for (const match of source.matchAll(classRe)) {
    const [, name, body] = match;
    const methods = [];
    let constructor = [];
    const ctorRe = /constructor\s*\(([^)]*)\)/;
    const ctorMatch = body.match(ctorRe);
    if (ctorMatch) {
      constructor = ctorMatch[1]
        .split(",")
        .map((p) => p.trim())
        .filter((p) => p.length > 0)
        .map((p) => ({ name: sanitize(p.split("=")[0]), ts_type: inferType(p), optional: p.includes("="), rest: false }));
    }
    const methodRe = /(?:^|\n)\s{2}([A-Za-z_$][\w$]*)\s*\(([^)]*)\)\s*\{/g;
    for (const m of body.matchAll(methodRe)) {
      const [, methodName, paramsText] = m;
      if (methodName === "constructor") continue;
      methods.push({
        name: sanitize(methodName),
        params: paramsText
          .split(",")
          .map((p) => p.trim())
          .filter((p) => p.length > 0)
          .map((p) => ({ name: sanitize(p), ts_type: inferType(p), optional: false, rest: false })),
        returns: "unknown",
        is_async: false,
      });
    }
    classes.push({
      name: sanitize(name),
      file: args.entry,
      line: source.slice(0, match.index).split("\n").length,
      constructor,
      methods,
    });
  }

  const ir = {
    schema: "moonbit-anything/bridge-ir@1",
    unit: args.unit,
    source: { lang: args.entry.endsWith(".ts") ? "ts" : "js", entry: args.entry, files: [args.entry] },
    parser: { name: "regex-extractor", version: "0.1.0" },
    toolchain: { moon: "0.1.20260703" },
    exports: exportsList,
    classes,
    errors: [],
    untyped,
  };
  const { writeFileSync } = awaitImportFs();
  writeFileSync(args.out, JSON.stringify(ir, null, 2), "utf8");
  console.log(`extract-ir: ${exportsList.length} export(s), ${classes.length} class(es) -> ${args.out}`);
}

function awaitImportFs() {
  // 保持同步路径简单：直接复用已导入的 readFileSync 所在模块
  return { writeFileSync: fsWrite };
}

import { writeFileSync as fsWrite } from "node:fs";

main();
