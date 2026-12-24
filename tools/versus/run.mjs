import { execFileSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { brotliCompressSync } from 'node:zlib';
import { launch } from '../chrome.mjs';
import { serve } from '../serve.mjs';

const [part = 'scroll', modules = join(import.meta.dirname, 'node_modules'), name] = process.argv.slice(2), names = ['React', 'Loomen'], here = import.meta.dirname, root = join(here, '../..'), folder = join(root, `build/versus-${part}`);
if (!existsSync(join(modules, 'react')) || !existsSync(join(root, 'build/demo/loom.wasm'))) {
  console.log('VERDICT failed: run npm install in tools/versus and node tools/demo.mjs first');
  process.exit(1);
}
if (!name) {
  prepare();
  const lines = names.map(name => execFileSync(process.execPath, [import.meta.filename, part, modules, name], { encoding: 'utf8' }).trim().split('\n'));
  for (const [at] of lines[0].slice(0, -1).entries()) for (const list of lines) console.log(list[at]);
  console.log(`VERDICT ok: ${part} measured`);
  process.exit(0);
}

const { call, run, steady, finish, endpoint } = await launch([], 100), pause = time => new Promise(done => setTimeout(done, time)), middle = list => [...list].sort((a, b) => a - b)[list.length >> 1];
const browser = new WebSocket(endpoint), asked = new Map();
let last = 0;
await new Promise(done => { browser.onopen = done; });
browser.onmessage = ({ data }) => { const { id, result } = JSON.parse(data); asked.get(id)?.(result); };
const spent = async () => {
  const { processInfo } = await new Promise(done => { asked.set(++last, done); browser.send(JSON.stringify({ id: last, method: 'SystemInfo.getProcessInfo' })); });
  const ids = ['renderer', 'GPU'].flatMap(kind => processInfo.filter(({ type }) => type === kind).map(({ id }) => String(id)));
  return execFileSync('python3', [join(here, 'cycles.py'), ...ids]).toString().trim().split('\n').map(line => line.split(' ').map(Number)).reduce(([work, memory], [more, held]) => [work + more / 1e6, memory + held / 1048576], [0, 0]);
};
const address = await serve(join(folder, name));
await call('Page.enable');
await call('Network.enable');
await call('Emulation.setDeviceMetricsOverride', { width: 390, height: 720, deviceScaleFactor: 2, mobile: false });
const visit = async turn => {
  await call('Page.navigate', { url: 'about:blank' });
  await pause(200);
  await call('Page.navigate', { url: `${address}?turn=${turn}` });
  return steady(`new Promise(done => { const look = () => location.search === '?turn=${turn}' && performance.getEntriesByName('seen').length ? done(performance.getEntriesByName('seen')[0].startTime) : setTimeout(look, 5); look(); })`);
};
const count = async act => {
  await run('globalThis.gaps = []; { let before = performance.now(); const step = now => { gaps.push(now - before); before = now; globalThis.watching = requestAnimationFrame(step); }; watching = requestAnimationFrame(step); } 1');
  const [before] = await spent();
  await act();
  const [after] = await spent(), gaps = await run('cancelAnimationFrame(watching); gaps.slice(2)');
  return { work: (after - before) / gaps.length, all: after - before, frames: gaps.length, late: gaps.filter(gap => gap > 25).length };
};
const scroll = async times => { for (let turn = 0; turn < times; turn++) await call('Input.synthesizeScrollGesture', { x: 195, y: 360, yDistance: turn % 2 ? 1800 : -1800, xDistance: 0, speed: 1500, gestureSourceType: 'mouse' }); };
const say = text => console.log(name.padEnd(7), text);

if (part === 'start') {
  for (const [net, speed] of Object.entries({ 'this computer': null, '50 Mbps': [50, 20], '9 Mbps': [9, 60] })) {
    const times = [];
    for (let turn = 0; turn < 6; turn++) {
      await call('Network.setCacheDisabled', { cacheDisabled: true });
      await call('Network.emulateNetworkConditions', { offline: false, latency: speed?.[1] ?? 0, downloadThroughput: speed ? speed[0] * 125000 : -1, uploadThroughput: -1 });
      times.push(await visit(`${net.length}${turn}`));
    }
    const bytes = await run(`performance.getEntriesByType('resource').concat(performance.getEntriesByType('navigation')).reduce((sum, { encodedBodySize }) => sum + encodedBodySize, 0)`);
    say(`${net}: seen after ${middle(times.slice(1)).toFixed(0)} ms, ${(bytes / 1024).toFixed(0)} KB`);
  }
}
if (part === 'scroll') {
  await visit(1);
  await scroll(2);
  await pause(5000);
  for (const total of [1000, 40]) {
    await visit(total);
    if (total < 1000) await run(`act('total', ${total})`);
    await pause(1500);
    const rest = await count(() => pause(3000)), first = await count(() => scroll(3)), again = await count(() => scroll(4));
    say(`${total} rows, million instructions a frame: three dots at rest ${rest.work.toFixed(1)}, first scroll ${first.work.toFixed(1)}, scroll ${again.work.toFixed(1)}; late frames ${first.late + again.late} of ${first.frames + again.frames}`);
  }
}
if (part === 'many') {
  const picks = turns => run(`(async () => { for (let turn = 0; turn < ${turns}; turn++) { act('chosen', turn % 9 + 1); await new Promise(requestAnimationFrame); } })()`);
  for (const total of [1000, 10000]) {
    await visit(total);
    await pause(1000);
    const shown = await run(`new Promise(done => { const from = performance.now(); act('total', ${total + 1}); requestAnimationFrame(() => setTimeout(() => done(performance.now() - from))); })`);
    await pause(1500);
    await picks(20);
    const { all, late } = await count(() => picks(180));
    say(`${total} rows: ${total > 1000 ? `shown after ${shown.toFixed(0)} ms, ` : ''}choosing another row takes ${(all / 180).toFixed(1)} million instructions, ${late} late frames of 180`);
  }
}
if (part === 'memory') {
  await visit(1);
  await pause(3000);
  const words = [];
  for (const total of [1000, 10000]) {
    if (total > 1000) await run(`act('total', ${total})`);
    await scroll(2);
    await pause(3000);
    await call('HeapProfiler.collectGarbage');
    await pause(1000);
    words.push(`${total} rows ${(await spent())[1].toFixed(0)} MB`);
  }
  say(words.join(', '));
}
finish(`ok: ${part} measured`, 0);

function prepare() {
  for (const name of names) mkdirSync(join(folder, name), { recursive: true });
  createRequire(join(modules, 'x.js'))('esbuild').buildSync({ entryPoints: [join(here, 'react.jsx')], bundle: true, minify: true, format: 'esm', jsx: 'automatic', outfile: join(folder, 'React/app.js'), nodePaths: [modules], define: { 'process.env.NODE_ENV': '"production"' }, logLevel: 'warning' });
  writeFileSync(join(folder, 'React/app.js.br'), brotliCompressSync(readFileSync(join(folder, 'React/app.js'))));
  cpSync(join(here, 'react.html'), join(folder, 'React/index.html'));
  for (const name of ['web', 'loom.wasm', 'loom.wasm.br', 'scenes.bin', 'scenes.bin.br']) cpSync(join(root, 'build/demo', name), join(folder, 'Loomen', name), { recursive: true });
  cpSync(join(here, 'loomen.html'), join(folder, 'Loomen/index.html'));
  cpSync(join(here, 'loomen.mjs'), join(folder, 'Loomen/app.js'));
}
