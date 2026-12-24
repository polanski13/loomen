import { spawn } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { availableParallelism } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
const tools = dirname(fileURLToPath(import.meta.url));
const root = dirname(tools);
const suite = join(root, 'build/tests/out/Products/Debug-webassembly-wasm32/LoomTests-test-runner.wasm');
const run = (args, limit = 900_000) => new Promise(done => {
  const child = spawn(process.execPath, ['--no-warnings', '--stack-size=3900', join(tools, 'wasi.mjs'), suite, ...args]);
  let out = '';
  const timer = setTimeout(() => { out += '\nTIMEOUT'; child.kill('SIGKILL'); }, limit);
  child.stdout.on('data', d => out += d);
  child.stderr.on('data', d => out += d);
  child.on('close', code => { clearTimeout(timer); done({ code, out }); });
});
const listed = await run(['--list-tests']);
const names = listed.out.split('\n').map(l => l.trim()).filter(l => /^LoomTests\.\w+\/\w+/.test(l));
if (!names.length) { console.log(listed.out.slice(0, 2000)); console.log('VERDICT failed: no tests listed'); process.exit(1); }
const wanted = process.argv[2];
const classes = [...new Set(names.map(n => n.split('/')[0]))].filter(c => !wanted || c.includes(wanted));
const results = [];
const pending = [...classes];
await Promise.all(Array.from({ length: Math.max(2, availableParallelism() - 4) }, async () => {
  for (let name; (name = pending.shift());) {
    const state = new Map();
    const tests = names.filter(n => n.startsWith(name + '/'));
    let out = '';
    for (let left = tests; left.length;) {
      const part = await run([left.length === tests.length ? name : left.join(',')]);
      const before = state.size;
      for (const m of part.out.matchAll(/Test Case '([^']+)' (passed|failed|skipped|started)/g)) state.set(m[1], m[2]);
      out += part.out;
      if (state.size === before) break;
      left = tests.filter(n => !state.has(n.replace('/', '.').replace('LoomTests.', '')) && !state.has(n.replace('/', '.')));
    }
    results.push({ name, state, out });
  }
}));
const tally = { passed: 0, failed: 0, skipped: 0, crashed: 0, unreached: 0 };
const bad = [];
for (const r of results.sort((a, b) => a.name.localeCompare(b.name))) {
  const total = names.filter(n => n.startsWith(r.name + '/')).length;
  for (const [test, s] of r.state) {
    const kind = s === 'started' ? 'crashed' : s;
    tally[kind]++;
    if (kind === 'failed' || kind === 'crashed') bad.push({ test, kind, why: r.out.split('\n').filter(l => (kind === 'crashed' ? /Fatal error|RangeError|RuntimeError|TIMEOUT/ : new RegExp(`${test.split('.')[1]} : `)).test(l)).slice(0, 3) });
  }
  tally.unreached += total - r.state.size;
}
writeFileSync(join(root, 'build/tests.json'), JSON.stringify({ tally, bad }, null, 1));
for (const b of bad) console.log(`${b.kind} ${b.test}\n${b.why.map(w => '    ' + w.slice(-230)).join('\n')}`);
const ok = !bad.length && tally.passed > 0 && tally.unreached === 0;
console.log(`VERDICT ${ok ? 'ok' : 'failed'}: ${classes.length} classes, ${names.length} tests listed, ${JSON.stringify(tally)}`);
process.exitCode = ok ? 0 : 1;
