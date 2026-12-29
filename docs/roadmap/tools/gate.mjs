#!/usr/bin/env node
// 门禁：逐条运行 <规划目录>/CONFIG.md "门禁和基线"表里的命令，任何一条失败整体就失败。
// 为什么要它：门禁是好几条分开的命令时，执行者容易只看最后一条的退出码，前面失败了也照样合并。
// 零依赖，需要 Node 18 以上；Windows、macOS、Linux 都能跑（命令交给系统默认的 shell：Windows 上是 cmd.exe，
// 所以门禁命令里不要用管道到 tail/grep、不要用 VAR=x 前缀，Python 加 -X utf8）。
//
// 用法：
//   node gate.mjs <规划目录>                    跑"全"级：没标级别的和标了（快）的
//   node gate.mjs <规划目录> --level 快         只跑标了（快）的，实现过程中用
//   node gate.mjs <规划目录> --level 慢         全部都跑，包括标了（慢）的
//   node gate.mjs <规划目录> --base HEAD~1      命令里的 {base} 换成这个（默认是配置里的集成分支）。别写 HEAD^1：cmd.exe 会吃掉 ^
//   node gate.mjs <规划目录> --affected         写了"触发路径"的行，只在 {base} 之后（含未提交的）改到这些路径时才跑
//   node gate.mjs <规划目录> --retry            失败的行原样重跑一次；重跑通过记为"不稳定"，整体仍算通过，输出写明是哪几条
//   node gate.mjs <规划目录> --list             只列出会跑哪些命令，不跑
//
// 每行第一次就通过时记下耗时（存在 git 目录里的 dev-loop-gate-times.json，不进仓库、各工作目录共用，只记本机），
// 之后某行比本机平时慢 3 倍以上，输出里写明"机器负载可能偏高"：负载高时测试会随机超时，先怀疑环境再怀疑改动。
//
// 门禁表的写法：| 检查 | 命令 | 基线 | 目标 | 记录日期 |。命令用一段反引号包起来，多条命令在这一段里用 && 连起来；
// 反引号外面的字当说明，不执行。一栏里有好几段反引号时看不出哪些是命令，报错退出，不猜。
// "检查"一栏写"测试（快）"或"端到端（慢）"来标级别。命令在仓库根运行。
// 可以另加一栏"触发路径"：写 glob，用顿号或逗号隔开（frontend/**、package.json、*.go），不带 / 的按文件名匹配。
// 只有加了 --affected 才按它跳过；没写触发路径的行总是跑。跳过的行没有跑，也没有存下来的旧结果可沿用，
// 所以只带 --affected 通过的提交不能当作"整套门禁通过"。
// "全"级加 --affected 时，写了触发路径的（慢）行也算进来，改到它的路径才跑：改了页面就跑相关的端到端，
// 不用等到每 10 项一次的慢门禁（试用中一条断言旧行为的端到端因此一直红着没人发现）。没写触发路径的（慢）行照旧不跑。
// 退出码：0 全部通过；1 有失败；2 参数错误或门禁表是空的。

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const args = process.argv.slice(2);
const value = (name) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : null; };
const rArg = args.find((a, i) => !a.startsWith('--') && !['--level', '--base'].includes(args[i - 1]));
const affected = args.includes('--affected');
const retry = args.includes('--retry');
const die = (m) => { console.error(m); process.exit(2); };
if (!rArg) die('用法：node gate.mjs <规划目录> [--level 快|全|慢] [--base 分支] [--affected] [--retry] [--list]');
let level = value('--level') || '全';
if (!['快', '全', '慢'].includes(level)) die('--level 只能是 快、全、慢');

const R = path.resolve(rArg);
const cfgPath = path.join(R, 'CONFIG.md');
if (!fs.existsSync(cfgPath)) die(`找不到 ${cfgPath}`);
const cfg = fs.readFileSync(cfgPath, 'utf8');
const top = spawnSync('git', ['rev-parse', '--show-toplevel'], { cwd: R, encoding: 'utf8' });
const ROOT = top.status === 0 ? top.stdout.trim() : path.resolve(R, '..', '..');
const branch = (/^-\s*集成分支[:：]\s*`?([^`\s]+)`?/m.exec(cfg) || [])[1] || 'dev-loop';
const base = value('--base') || branch;

// 读门禁表：从"## 门禁和基线"到下一个二级标题之间，第一张表
const section = (cfg.split(/^## 门禁和基线\s*$/m)[1] || '').split(/^## /m)[0];
const lines = section.split('\n').filter((l) => l.startsWith('|'));
const cellsOf = (l) => l.split('|').slice(1, -1).map((c) => c.trim());
const ti = cellsOf(lines[0] || '').findIndex((h) => /触发/.test(h));
const rows = lines.slice(2).map(cellsOf)
  // 一栏里有一段反引号时只取它，旁边的说明文字不要；没有反引号时整栏就是命令；有几段时看不出哪些是命令，报错，不猜
  .map((c) => {
    const [name = '', cell = ''] = c;
    const spans = [...cell.matchAll(/`([^`]+)`/g)].map((m) => m[1].trim());
    const paths = ti >= 0 ? (c[ti] || '').replace(/`/g, '').split(/[、,，\s]+/).filter((p) => p && !/^\{\{/.test(p)) : [];
    return { name, spans: spans.length, cmd: (spans.length ? spans[0] : cell).trim(), paths };
  })
  .filter((r) => r.cmd && !/^\{\{.*\}\}$/.test(r.cmd) && !/^\{\{/.test(r.name));
const ambiguous = rows.filter((r) => r.spans > 1);
if (ambiguous.length) die(`门禁表里这些行的"命令"一栏有好几段反引号，看不出哪些是要执行的命令：\n${ambiguous.map((r) => `  ${r.name}`).join('\n')}\n多条命令写进同一段反引号，用 && 连起来；说明文字里不要用反引号。改完用 --list 核对`);
if (!rows.length) die(`${cfgPath} 的"门禁和基线"表里没有命令。规划侧要先把门禁命令写进去`);

const rank = (name) => (/（快）|\(快\)/.test(name) ? 0 : /（慢）|\(慢\)/.test(name) ? 2 : 1);
// 门禁表里一行（快）都没有时，--level 快 退回"全"级：小项目整套就很快，没必要标；
// 执行者提示词写着"实现中可加 --level 快"，在这种项目上原来会报参数错误、退出码 2（评测中冷读的执行者发现）
if (level === '快' && !rows.some((r) => rank(r.name) === 0)) {
  console.log('门禁表里没有标（快）的行，这次按"全"级跑');
  level = '全';
}
const want = { 快: 0, 全: 1, 慢: 2 }[level];
const picked = rows.filter((r) => (level === '快' ? rank(r.name) === 0 : rank(r.name) <= want || (level === '全' && affected && r.paths.length > 0)))
  // cmd.exe 把 ^ 当转义符，HEAD^1 交给它会变成 HEAD1，所以实际运行的命令里转义一次；显示照原样
  .map((r) => ({ ...r, run: r.cmd.split('{base}').join(process.platform === 'win32' ? base.replace(/\^/g, '^^') : base), cmd: r.cmd.split('{base}').join(base) }));
if (!picked.length) die(`级别"${level}"下没有要跑的门禁`);

// --affected：改动的文件 = {base} 到 HEAD 的提交 + 未提交的 + 没跟踪的。glob：** 跨目录，* 和 ? 不跨，{a,b} 任选
const toRe = (p) => new RegExp(`^${p
  .replace(/[.+^$()|[\]\\]/g, '\\$&')
  .replace(/\{([^}]*)\}/g, (_, a) => `(${a.split(',').join('|')})`)
  .replace(/\*\*\//g, '\u0000').replace(/\*\*/g, '\u0001').replace(/\*/g, '[^/]*').replace(/\?/g, '[^/]')
  .replace(/\u0000/g, '(.*/)?').replace(/\u0001/g, '.*')}${p.endsWith('/') ? '' : '$'}`);
const matches = (p, f) => toRe(p).test(p.includes('/') ? f : f.split('/').pop());
let changed = null;
if (affected) {
  // quotepath=false：中文等非 ASCII 路径不加引号和转义；--no-renames：改名的文件新旧路径都算改动
  const git = (...a) => spawnSync('git', ['-c', 'core.quotepath=false', ...a], { cwd: ROOT, encoding: 'utf8', maxBuffer: 1 << 26 });
  const parts = [git('diff', '--name-only', '--no-renames', `${base}...HEAD`), git('diff', '--name-only', '--no-renames', 'HEAD'), git('ls-files', '--others', '--exclude-standard')];
  if (parts.some((p) => p.status !== 0)) die(`--affected 要用 git 算改动的文件，但失败了：${parts.map((p) => p.stderr).join('').trim()}`);
  changed = [...new Set(parts.flatMap((p) => p.stdout.split('\n').map((s) => s.trim()).filter(Boolean)))];
}
const skip = (r) => changed !== null && r.paths.length > 0 && !changed.some((f) => r.paths.some((p) => matches(p, f)));
const skipped = picked.filter(skip);
const why = (r) => `跳过  ${r.name}：自 ${base} 起没有改到 ${r.paths.join('、')}，这一行本次没跑`;

if (args.includes('--list')) {
  for (const r of picked) console.log(skip(r) ? why(r) : `${r.name}：${r.cmd}`);
  process.exit(0);
}

// 本机平时的耗时：每行保留最近 5 次第一次就通过的秒数，取中位数
const gitDir = spawnSync('git', ['rev-parse', '--git-common-dir'], { cwd: ROOT, encoding: 'utf8' });
const timesFile = gitDir.status === 0 ? path.resolve(ROOT, gitDir.stdout.trim(), 'dev-loop-gate-times.json') : null;
let times = {};
try { if (timesFile && fs.existsSync(timesFile)) times = JSON.parse(fs.readFileSync(timesFile, 'utf8')) || {}; } catch { times = {}; }
const usual = (name) => {
  const xs = Array.isArray(times[name]) ? [...times[name]].sort((a, b) => a - b) : [];
  return xs.length >= 2 ? xs[Math.floor(xs.length / 2)] : null;
};
const slow = [];
const slowNote = (r, sec) => {
  const u = usual(r.name);
  if (u === null || sec < 3 * u || sec - u < 2) return '';
  slow.push(r.name);
  return `；本机平时约 ${u.toFixed(1)} 秒，这次慢了 ${(sec / u).toFixed(1)} 倍，机器负载可能偏高`;
};
// 每行的完整输出：放在 git 目录的 dev-loop-gate-logs/ 下（不进仓库、不在工作目录里），只留最近 10 次。
// 原来放在系统临时目录、从不清理，试用的机器上积了 400 多个目录；不在 git 仓库里时才退回系统临时目录
const logRoot = gitDir.status === 0 ? path.resolve(ROOT, gitDir.stdout.trim(), 'dev-loop-gate-logs') : os.tmpdir();
fs.mkdirSync(logRoot, { recursive: true });
const logDir = fs.mkdtempSync(path.join(logRoot, `${new Date().toISOString().replace(/[:.]/g, '-')}-`));
if (gitDir.status === 0) {
  try {
    const old = fs.readdirSync(logRoot).sort();
    for (const d of old.slice(0, Math.max(0, old.length - 10))) fs.rmSync(path.join(logRoot, d), { recursive: true, force: true });
  } catch { /* 清不掉旧日志不影响门禁结果 */ }
}
let failed = 0;
const flaky = [];
for (const r of skipped) console.log(why(r));
for (const [i, r] of picked.entries()) {
  if (skip(r)) continue;
  const t0 = Date.now();
  const run = () => spawnSync(r.run, { cwd: ROOT, shell: true, encoding: 'utf8', maxBuffer: 1 << 28 });
  let res = run();
  let out = `${res.stdout || ''}${res.stderr || ''}`;
  const log = path.join(logDir, `${i + 1}.log`);
  fs.writeFileSync(log, `$ ${r.cmd}\n${out}`);
  // --retry：失败的行原样重跑一次。第二次通过说明这条检查不稳定（负载、时序），整体算通过但如实写明；
  // 两次的输出都留在日志里，供登记修复任务。第二次仍失败才算失败
  if (res.status !== 0 && retry) {
    const first = out;
    res = run();
    out = `${res.stdout || ''}${res.stderr || ''}`;
    fs.writeFileSync(log, `$ ${r.cmd}\n----- 第一次（失败）-----\n${first}\n----- 重跑 -----\n${out}`);
    if (res.status === 0) {
      flaky.push(r.name);
      const s = (Date.now() - t0) / 1000;
      console.log(`不稳定  ${r.name}（第一次失败、重跑通过，${s.toFixed(1)} 秒${slowNote(r, s / 2)}）：两次的输出都在 ${log}`);
      continue;
    }
  }
  const secN = (Date.now() - t0) / 1000;
  const sec = secN.toFixed(1);
  const note = slowNote(r, retry && res.status !== 0 ? secN / 2 : secN);
  if (res.status === 0) {
    times[r.name] = [...(Array.isArray(times[r.name]) ? times[r.name] : []), Math.round(secN * 10) / 10].slice(-5);
    console.log(`通过  ${r.name}（${sec} 秒${note}）`);
    continue;
  }
  failed++;
  console.log(`失败  ${r.name}（${sec} 秒，退出码 ${res.status ?? res.signal}${note}）：${r.cmd}`);
  const tail = out.trimEnd().split('\n').slice(-30);
  for (const line of tail) console.log(`      ${line}`);
  console.log(`      完整输出：${log}`);
}
console.log(`\n门禁（${level}）：${picked.length - skipped.length} 条，${failed ? `${failed} 条失败` : '全部通过'}${flaky.length ? `（其中 ${flaky.length} 条不稳定、重跑才过：${flaky.join('、')}）` : ''}${skipped.length ? `，另有 ${skipped.length} 条没有相关改动、跳过` : ''}。${failed ? '' : '还要对照配置里的"目标"看数字有没有变差。'}`);
if (slow.length) console.log(`有 ${slow.length} 条比本机平时慢 3 倍以上（${slow.join('、')}）：机器负载可能偏高。失败的测试先单独重跑确认，再判断是不是改动造成的。`);
try { if (timesFile) fs.writeFileSync(timesFile, JSON.stringify(times, null, 2)); } catch { /* 记不下耗时不影响门禁结果 */ }
process.exit(failed ? 1 : 0);
