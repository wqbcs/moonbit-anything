#!/usr/bin/env node
// dev-loop 规范检查引擎。零依赖，需要 Node 18 以上；有 git 时更快、更准。
//
// 用法：
//   node check.mjs <规划目录>                       跑 <规划目录>/checks.json 里的全部规则
//   node check.mjs <规划目录> --base <分支或提交>    同时跑只看改动的规则（改源码必须改测试、提交说明格式、scope 为 changed 的规则）
//   node check.mjs <规划目录> --only 规则编号[,规则编号]
//   node check.mjs <规划目录> --list                列出规则
//   加 --json 输出机器可读的结果。
//
// 退出码：0 没有违反（或只有 warn 级别的）；1 有违反；2 规则文件或参数有错。
//
// 规则类型：
//   forbid          files 里的文件，任何一行匹配 pattern 就违反。适合"禁止写死颜色、禁止直接打印"。
//   imports         同上，但只看导入语句（import、export ... from、require(、from x import）。适合"某层不能依赖某层"。
//   require         files 里的每个文件都必须至少有一行匹配 pattern。
//   max-lines       files 里的文件不能超过 max 行。
//   require-test    和基准相比，改了 source 里的文件，就必须也改了 tests 里的文件。需要 --base。
//   commit-message  基准之后的每条提交说明都要匹配 pattern（匹配 allow 的除外）。需要 --base。
//
// 每条规则可以有：id（必填）、type（必填）、message、standard（对应 R/standards 里的领域名；还没有分领域规范时写 CONVENTIONS）、
//   exclude（不检查的文件）、scope（all 或 changed；changed 只看和基准相比改过的文件，用于老代码逐步收紧）、
//   severity（error 或 warn）。
// 单行豁免：在那一行写上 `dev-loop-allow: 规则编号 理由`。理由必填，评审时逐条看。

import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const args = process.argv.slice(2);
const flag = (name) => args.includes(name);
const value = (name) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : null; };
const asJson = flag('--json');
const base = value('--base');
const only = value('--only') ? value('--only').split(',').map((s) => s.trim()).filter(Boolean) : null;
const roadmapArg = args.find((a, i) => !a.startsWith('--') && !['--base', '--only'].includes(args[i - 1]));

function fail(msg) { console.error(msg); process.exit(2); }
if (!roadmapArg) fail('用法：node check.mjs <规划目录> [--base 分支] [--only 规则编号] [--list] [--json]');

const R = path.resolve(roadmapArg);
const configPath = path.join(R, 'checks.json');
if (!fs.existsSync(configPath)) {
  if (asJson) console.log(JSON.stringify({ rules: [], violations: 0, note: '没有 checks.json' }));
  else console.log('没有 checks.json，没有可跑的规则。');
  process.exit(0);
}

let config;
try { config = JSON.parse(fs.readFileSync(configPath, 'utf8')); } catch (e) { fail(`checks.json 不是合法的 JSON：${e.message}`); }

const git = (cwd, ...a) => spawnSync('git', a, { cwd, encoding: 'utf8', maxBuffer: 1 << 28 });
const top = git(R, 'rev-parse', '--show-toplevel');
const ROOT = config.root ? path.resolve(R, config.root) : (top.status === 0 ? top.stdout.trim() : path.resolve(R, '..', '..'));
const hasGit = git(ROOT, 'rev-parse', '--git-dir').status === 0;

// ---------- 规则文件的校验 ----------
const TYPES = ['forbid', 'imports', 'require', 'max-lines', 'require-test', 'commit-message'];
const NEEDS = {
  forbid: ['files', 'pattern'], imports: ['files', 'pattern'], require: ['files', 'pattern'],
  'max-lines': ['files', 'max'], 'require-test': ['source', 'tests'], 'commit-message': ['pattern'],
};
const configErrors = [];
const rules = Array.isArray(config.rules) ? config.rules : (configErrors.push('缺少 rules 数组'), []);
const seen = new Set();
rules.forEach((r, i) => {
  const at = `第 ${i + 1} 条规则${r && r.id ? `（${r.id}）` : ''}`;
  if (!r || typeof r !== 'object') { configErrors.push(`${at}不是对象`); return; }
  if (!r.id || typeof r.id !== 'string') configErrors.push(`${at}缺少 id`);
  else if (seen.has(r.id)) configErrors.push(`${at}的 id 重复`);
  else seen.add(r.id);
  if (!TYPES.includes(r.type)) { configErrors.push(`${at}的 type 只能是 ${TYPES.join('、')}`); return; }
  for (const k of NEEDS[r.type]) if (r[k] === undefined || r[k] === null || r[k] === '') configErrors.push(`${at}缺少 ${k}`);
  for (const k of ['pattern', 'allow']) {
    for (const p of [].concat(r[k] || [])) { try { new RegExp(p); } catch (e) { configErrors.push(`${at}的 ${k} 不是合法的正则：${p}`); } }
  }
  if (r.scope && !['all', 'changed'].includes(r.scope)) configErrors.push(`${at}的 scope 只能是 all 或 changed`);
  if (r.severity && !['error', 'warn'].includes(r.severity)) configErrors.push(`${at}的 severity 只能是 error 或 warn`);
  if (r.type === 'max-lines' && !(Number(r.max) > 0)) configErrors.push(`${at}的 max 要是正数`);
});
if (configErrors.length) fail(`checks.json 有错：\n  ${configErrors.join('\n  ')}`);

if (flag('--list')) {
  for (const r of rules) console.log(`${r.id}  ${r.type}${r.scope === 'changed' ? '（只看改动）' : ''}${r.severity === 'warn' ? '（警告）' : ''}  ${r.message || ''}`);
  process.exit(0);
}

// ---------- 文件清单和 glob ----------
function globToRegex(glob) {
  let re = '';
  for (let i = 0; i < glob.length; i += 1) {
    const c = glob[i];
    if (c === '*') {
      if (glob[i + 1] === '*') {
        if (glob[i + 2] === '/') { re += '(?:.*/)?'; i += 2; } else { re += '.*'; i += 1; }
      } else re += '[^/]*';
    } else if (c === '?') re += '[^/]';
    else if (c === '{') { const end = glob.indexOf('}', i); re += `(?:${glob.slice(i + 1, end).split(',').map((s) => s.replace(/[.+^$()|[\]\\]/g, '\\$&')).join('|')})`; i = end; }
    else re += c.replace(/[.+^$()|[\]\\]/g, '\\$&');
  }
  return new RegExp(`^${re}$`);
}
const matcher = (globs) => { const res = [].concat(globs || []).map(globToRegex); return (f) => res.some((re) => re.test(f)); };

let allFiles;
function listFiles() {
  if (allFiles) return allFiles;
  if (hasGit) {
    const r = git(ROOT, 'ls-files', '-co', '--exclude-standard', '-z');
    allFiles = r.stdout.split('\0').filter(Boolean).filter((f) => fs.existsSync(path.join(ROOT, f)));
  } else {
    allFiles = [];
    const skip = new Set(['.git', 'node_modules', '.dart_tool', 'build', 'dist', '.venv', '__pycache__']);
    const walk = (d) => {
      for (const e of fs.readdirSync(path.join(ROOT, d), { withFileTypes: true })) {
        const rel = d ? `${d}/${e.name}` : e.name;
        if (e.isDirectory()) { if (!skip.has(e.name)) walk(rel); } else allFiles.push(rel);
      }
    };
    walk('');
  }
  return allFiles;
}

let changed = null;
function changedFiles() {
  if (changed) return changed;
  if (!base || !hasGit) return null;
  const set = new Set();
  const add = (r) => r.stdout.split('\n').map((s) => s.trim()).filter(Boolean).forEach((f) => set.add(f));
  const d = git(ROOT, 'diff', '--name-only', `${base}...HEAD`);
  if (d.status !== 0) fail(`找不到基准 ${base}：${d.stderr.trim()}`);
  add(d);
  add(git(ROOT, 'diff', '--name-only'));
  add(git(ROOT, 'diff', '--name-only', '--cached'));
  add(git(ROOT, 'ls-files', '-o', '--exclude-standard'));
  changed = [...set].filter((f) => fs.existsSync(path.join(ROOT, f)));
  return changed;
}

const IMPORT_LINE = /^\s*(import\b|export\b.*\bfrom\b|from\s+\S+\s+import\b|part\b)|\brequire\s*\(/;
const allowed = (line, id) => {
  const m = /dev-loop-allow:\s*([\w.,-]+)\s+(\S.*)?/.exec(line);
  return m && m[1].split(',').includes(id) && m[2];
};

// ---------- 跑规则 ----------
const results = [];
for (const r of rules) {
  if (only && !only.includes(r.id)) continue;
  const res = { id: r.id, type: r.type, severity: r.severity || 'error', message: r.message || '', standard: r.standard || null, status: 'pass', hits: [], note: '' };
  results.push(res);
  const needsBase = r.type === 'require-test' || r.type === 'commit-message' || r.scope === 'changed';
  if (needsBase && !changedFiles()) { res.status = 'skip'; res.note = hasGit ? '需要 --base' : '不是 git 仓库'; continue; }

  if (r.type === 'commit-message') {
    const log = git(ROOT, 'log', '--format=%h%x09%s', `${base}..HEAD`);
    const pat = new RegExp(r.pattern);
    const allow = [].concat(r.allow || []).map((p) => new RegExp(p));
    for (const line of log.stdout.split('\n').filter(Boolean)) {
      const [hash, ...rest] = line.split('\t');
      const subject = rest.join('\t');
      if (!pat.test(subject) && !allow.some((a) => a.test(subject))) res.hits.push({ file: `提交 ${hash}`, line: 0, text: subject });
    }
  } else if (r.type === 'require-test') {
    const isSrc = matcher(r.source); const isTest = matcher(r.tests); const ex = matcher(r.exclude);
    const ch = changedFiles();
    const src = ch.filter((f) => isSrc(f) && !isTest(f) && !ex(f));
    if (src.length && !ch.some(isTest)) src.forEach((f) => res.hits.push({ file: f, line: 0, text: '改了源码，但没有改任何测试' }));
  } else {
    const inc = matcher(r.files); const ex = matcher(r.exclude);
    let files = listFiles().filter((f) => inc(f) && !ex(f));
    if (r.scope === 'changed') { const ch = new Set(changedFiles()); files = files.filter((f) => ch.has(f)); }
    const pat = r.pattern ? new RegExp(r.pattern) : null;
    for (const f of files) {
      let text;
      try { text = fs.readFileSync(path.join(ROOT, f), 'utf8'); } catch { continue; }
      if (text.includes('\0')) continue;
      const lines = text.split(/\r?\n/);
      if (r.type === 'max-lines') {
        const n = lines.length - (lines[lines.length - 1] === '' ? 1 : 0);
        if (n > Number(r.max)) res.hits.push({ file: f, line: 0, text: `${n} 行，上限 ${r.max}` });
      } else if (r.type === 'require') {
        if (!lines.some((l) => pat.test(l))) res.hits.push({ file: f, line: 0, text: `没有一行匹配 ${r.pattern}` });
      } else {
        lines.forEach((l, i) => {
          if (r.type === 'imports' && !IMPORT_LINE.test(l)) return;
          if (pat.test(l) && !allowed(l, r.id)) res.hits.push({ file: f, line: i + 1, text: l.trim().slice(0, 160) });
        });
      }
    }
    res.checked = files.length;
    if (files.length === 0 && r.scope !== 'changed') { res.status = 'warn'; res.note = '没有匹配的文件，检查 files 的写法'; }
  }
  if (res.hits.length) res.status = res.severity === 'warn' ? 'warn' : 'fail';
}

const violations = results.filter((r) => r.status === 'fail').length;
if (asJson) {
  console.log(JSON.stringify({ root: ROOT, base, rules: results, violations }, null, 2));
} else {
  const label = { pass: '通过', fail: '违反', warn: '警告', skip: '跳过' };
  for (const r of results) {
    const extra = r.note ? `（${r.note}）` : r.checked !== undefined ? `（查了 ${r.checked} 个文件）` : '';
    console.log(`${label[r.status]}：${r.id}${extra}${r.status === 'fail' || r.status === 'warn' ? `  ${r.message}` : ''}`);
    for (const h of r.hits.slice(0, 20)) console.log(`    ${h.file}${h.line ? `:${h.line}` : ''}  ${h.text}`);
    if (r.hits.length > 20) console.log(`    ……还有 ${r.hits.length - 20} 处`);
    if ((r.status === 'fail' || r.status === 'warn') && r.standard) console.log(`    规范：${r.standard === 'CONVENTIONS' ? 'CONVENTIONS.md' : `standards/${r.standard}.md`}`);
  }
  console.log(`\n${results.length} 条规则，${violations} 条违反`);
}
process.exit(violations ? 1 : 0);
