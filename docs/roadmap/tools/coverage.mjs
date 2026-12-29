#!/usr/bin/env node
// 覆盖率门禁。零依赖，读 lcov 格式的覆盖率报告（Flutter、Dart、c8、Jest、Vitest、pytest-cov、Go 的转换工具都能输出）。
//
// 用法：
//   node coverage.mjs <lcov 文件> --min 80                      全部文件的行覆盖率不低于 80%
//   node coverage.mjs <lcov 文件> --min 80 --base <分支或提交>   只算和基准相比改过的文件，用于老项目逐步提高
//   node coverage.mjs <lcov 文件> --min 80 --exclude '**/*.g.dart' --exclude 'lib/generated/**'
//   加 --json 输出机器可读的结果。
//
// 退出码：0 达标；1 不达标；2 参数错误或读不了报告。
//   不同的工具生成报告：
//   Flutter：flutter test --coverage                     → coverage/lcov.info
//   Node：   c8 --reporter=lcov node --test               → coverage/lcov.info
//   Python： pytest --cov --cov-report=lcov               → coverage.lcov

import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const args = process.argv.slice(2);
const values = (name) => args.flatMap((a, i) => (a === name ? [args[i + 1]] : []));
const value = (name) => values(name)[0] ?? null;
const asJson = args.includes('--json');
const file = args.find((a, i) => !a.startsWith('--') && !['--min', '--base', '--exclude'].includes(args[i - 1]));
const min = Number(value('--min') ?? 0);
const base = value('--base');
const excludes = values('--exclude');

const die = (m) => { console.error(m); process.exit(2); };
if (!file) die('用法：node coverage.mjs <lcov 文件> --min 80 [--base 分支] [--exclude glob] [--json]');
if (!fs.existsSync(file)) die(`找不到覆盖率报告 ${file}。先运行测试生成它。`);
if (!(min >= 0 && min <= 100)) die('--min 要在 0 到 100 之间');

function globToRegex(glob) {
  let re = '';
  for (let i = 0; i < glob.length; i += 1) {
    const c = glob[i];
    if (c === '*') {
      if (glob[i + 1] === '*') {
        if (glob[i + 2] === '/') { re += '(?:.*/)?'; i += 2; } else { re += '.*'; i += 1; }
      } else re += '[^/]*';
    } else if (c === '?') re += '[^/]';
    else re += c.replace(/[.+^$()|[\]\\{}]/g, '\\$&');
  }
  return new RegExp(`^${re}$`);
}
const exRes = excludes.map(globToRegex);

// 报告里的路径可能是绝对路径，也可能相对于仓库根。统一成相对于仓库根的路径。
const top = spawnSync('git', ['rev-parse', '--show-toplevel'], { encoding: 'utf8' });
const repoRoot = top.status === 0 ? top.stdout.trim() : process.cwd();
const norm = (p) => {
  const abs = path.isAbsolute(p) ? p : path.resolve(repoRoot, p);
  return path.relative(repoRoot, abs).split(path.sep).join('/');
};

const records = new Map();
let current = null;
for (const raw of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
  const line = raw.trim();
  if (line.startsWith('SF:')) { current = { file: norm(line.slice(3)), found: 0, hit: 0, lines: new Map() }; }
  else if (line.startsWith('DA:') && current) {
    const [n, count] = line.slice(3).split(',');
    current.lines.set(n, Math.max(current.lines.get(n) || 0, Number(count) || 0));
  } else if (line === 'end_of_record' && current) {
    const prev = records.get(current.file);
    if (prev) for (const [n, c] of current.lines) prev.lines.set(n, Math.max(prev.lines.get(n) || 0, c));
    else records.set(current.file, current);
    current = null;
  }
}
if (records.size === 0) die(`${file} 里没有覆盖率记录。确认它是 lcov 格式。`);

let files = [...records.values()].filter((r) => !exRes.some((re) => re.test(r.file)));
let scope = '全部文件';
if (base) {
  const d = spawnSync('git', ['diff', '--name-only', `${base}...HEAD`], { cwd: repoRoot, encoding: 'utf8' });
  if (d.status !== 0) die(`找不到基准 ${base}`);
  const w = spawnSync('git', ['diff', '--name-only'], { cwd: repoRoot, encoding: 'utf8' });
  const changed = new Set(`${d.stdout}\n${w.stdout}`.split('\n').map((s) => s.trim()).filter(Boolean));
  files = files.filter((r) => changed.has(r.file));
  scope = `和 ${base} 相比改过的 ${files.length} 个文件`;
}

let found = 0;
let hit = 0;
const rows = files.map((r) => {
  const f = r.lines.size;
  const h = [...r.lines.values()].filter((c) => c > 0).length;
  found += f; hit += h;
  return { file: r.file, found: f, hit: h, pct: f ? (h * 100) / f : 100 };
}).sort((a, b) => a.pct - b.pct);
const pct = found ? (hit * 100) / found : 100;
const ok = pct + 1e-9 >= min;

if (asJson) {
  console.log(JSON.stringify({ scope, min, pct: Number(pct.toFixed(2)), lines: found, covered: hit, ok, lowest: rows.slice(0, 10) }, null, 2));
} else {
  console.log(`行覆盖率：${pct.toFixed(2)}%（${hit}/${found} 行，${scope}），要求不低于 ${min}%：${ok ? '达标' : '不达标'}`);
  if (!ok || args.includes('--verbose')) {
    console.log('覆盖率最低的文件：');
    for (const r of rows.slice(0, 10)) console.log(`  ${r.pct.toFixed(1).padStart(5)}%  ${r.file}  (${r.hit}/${r.found})`);
  }
}
process.exit(ok ? 0 : 1);
