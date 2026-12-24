import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { shorten } from '../demo/link.mjs';
import { launch } from './chrome.mjs';
import { compare } from './pictures.mjs';
import { serve } from './serve.mjs';

const [rounds = '60', seed = '1'] = process.argv.slice(2), root = join(import.meta.dirname, '..'), site = await serve(join(root, 'build/demo'));
const { call, run, steady, finish } = await launch(['--window-size=1360,860'], 110), wrong = [], pause = time => new Promise(done => setTimeout(done, time));
const need = (truth, text) => { if (!truth) wrong.push(text); }, screens = Object.fromEntries(['inbox', 'player', 'controls'].map(name => [name, readFileSync(join(root, `demo/screens/${name}.loom`), 'utf8')]));
let state = Number(seed), turn = 0;
const random = top => { state = state * 48271 % 2147483647; return state % top; };
const key = async (name, code, more = {}) => { for (const type of ['keyDown', 'keyUp']) await call('Input.dispatchKeyEvent', { type, key: name, code: name, windowsVirtualKeyCode: code, ...type === 'keyDown' ? more : {} }); };
const type = text => call('Input.insertText', { text }), until = (truth, name, time = 6000) => steady(`new Promise(done => { const end = performance.now() + ${time}, look = () => { let yes = false; try { yes = ${truth}; } catch {} if (yes || performance.now() > end) done(Boolean(yes)); else setTimeout(look, 15); }; look(); })`).then(yes => need(yes, `${name} did not happen`));
const visit = async (hash, width = 1360, height = 860) => {
  await call('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 2, mobile: false });
  await call('Page.navigate', { url: `${site}?theme=Day&turn=${++turn}#${hash}` });
  await until(`location.search.includes('turn=${turn}') && document.getElementById('name').textContent && (loomen.screen || !document.getElementById('wait').hidden)`, `opening ${hash.slice(0, 20)}`);
  await run(compare);
};
const at = (from, to = from) => run(`(() => { const field = document.getElementById('field'); field.focus(); field.setSelectionRange(${from}, ${to}); })()`);
const text = () => run(`document.getElementById('field').value`), value = name => run(`JSON.stringify(loomen.screen.value('${name}'))`);
const fault = () => run(`document.getElementById('fault').hidden ? '' : document.getElementById('fault').textContent`), name = () => run(`document.getElementById('name').textContent`);
const look = async place => { const { points, blank } = await run('compare()'); need(points <= 4 && !blank, `${place}: ${blank ? 'a blank picture' : `${points} points are not as drawn from nothing`}`); };
const print = () => run(`(() => { const canvas = document.querySelector('canvas'), copy = new OffscreenCanvas(canvas.width, canvas.height), context = copy.getContext('2d', { willReadFrequently: true }); loomen.screen.refresh(); context.drawImage(canvas, 0, 0); let sum = 0; for (const byte of context.getImageData(0, 0, copy.width, copy.height).data) sum = (sum * 31 + byte) % 4294967291; return sum; })()`);
const begin = async () => {
  await run(`document.getElementById('edit').click()`);
  await until(`document.activeElement.id === 'field' && !/loading/.test(document.getElementById('name').textContent)`, 'loading the editor');
};

await call('Page.enable');
await call('Page.addScriptToEvaluateOnNewDocument', { source: `globalThis.faults = []; for (const kind of ['error', 'unhandledrejection']) addEventListener(kind, event => faults.push(String(event.reason?.stack ?? event.message)));` });
await visit('player');
const asked = () => run(`performance.getEntriesByType('resource').map(({ name }) => name.split('/').pop())`);
need(!(await asked()).some(file => /^(compiler|workshop|editor|modules|live)/.test(file)), 'the page asks for the editor before Edit is pressed');

await begin();
need(await text() === screens.player, 'the editor does not hold the file');
await run(`loomen.screen.call('key', 'right'); loomen.screen.set('open', true)`);
await pause(700);
const wide = screens.player.indexOf('Library');
await at(wide, wide + 7);
await type('Records');
await until(`location.hash.startsWith('#player~')`, 'the change in the address');
need(await value('open') === 'true' && await value('current') === '1', `a change forgets the state: open ${await value('open')}, current ${await value('current')}`);
need((await name()).endsWith(', changed'), `the changed file is called ${await name()}`);
await pause(400);
await look('after a change');

const good = await print(), line = screens.player.split('\n').findIndex(row => row.includes('func step')) + 1, start = (await text()).indexOf('func step');
await at(start);
await type('Tex(');
need(await fault() === '', 'the mistake is shown while typing');
await until(`!document.getElementById('fault').hidden`, 'showing the mistake');
need((await fault()).startsWith(`Line ${line}: `), `the mistake on line ${line} is shown as "${await fault()}"`);
const [row, message, first] = await run(`(() => { const top = id => document.getElementById(id).getBoundingClientRect(); return [top('row').top, top('fault').top, top('field').top]; })()`);
need(Math.abs(row - first - 4 - (line - 1) * 20) < 1 && message >= row + 20 && message < row + 30, `the mark is at ${row - first}, the message at ${message - row} from it`);
need(await print() === good, 'the picture changes on a mistake');
await run(`document.getElementById('code').scrollTop = 9999; new Promise(done => setTimeout(done, 100))`);
need(await run(`(() => { const box = document.getElementById('code').getBoundingClientRect(), { top, bottom } = document.getElementById('fault').getBoundingClientRect(); return top >= box.top && bottom <= box.bottom; })()`), 'the message leaves with its line');
await run(`document.getElementById('fault').click()`);
need(await run(`document.activeElement.id === 'field' && document.getElementById('field').value.slice(0, document.getElementById('field').selectionStart).split('\\n').length`) === line, 'the message does not lead to its line');
await at(start, start + 4);
await key('Backspace', 8);
await until(`document.getElementById('fault').hidden && !document.getElementById('field').hasAttribute('aria-invalid')`, 'forgetting the mistake');

await at(0);
await key('Tab', 9);
need((await text()).startsWith('    title'), 'Tab does not indent');
await key('Tab', 9, { modifiers: 8 });
need((await text()).startsWith('title'), 'Shift and Tab do not move the line back');
const brace = (await text()).indexOf('on key(name) {') + 14;
await at(brace);
await key('Enter', 13, { text: '\r' });
need((await text()).slice(brace, brace + 5) === '\n    ', 'Enter after a bracket does not go deeper');
await key('z', 90, { modifiers: 4, commands: ['undo'] });
need((await text()).slice(brace, brace + 10) === '\n    if na', `undo gives ${JSON.stringify((await text()).slice(brace, brace + 10))}`);
await key('Escape', 27);
await key('Tab', 9);
need(await run('document.activeElement.id') !== 'field', 'Escape and Tab do not leave the editor');

await run(`document.getElementById('reset').click()`);
await until(`location.hash === '#player' && document.getElementById('reset').hidden`, 'going back to the original');
need(await text() === screens.player, 'Reset does not bring the original back');
await key('z', 90, { modifiers: 4, commands: ['undo'] });
need((await text()).includes('Records'), 'Reset cannot be undone');

const changed = screens.inbox.replace('"Nina Farrow"', '"Zoe Quartz"').replace('state chosen = 1', 'state chosen = 2'), link = `inbox~${await shorten(changed)}`;
await visit(link);
await until('Boolean(loomen.screen)', 'opening a link');
need(await text() === changed && await value('chosen') === '2', 'the link opens another screen');
await pause(500);
await look('from a link');
await run(`document.getElementById('tab-controls').click()`);
await until(`loomen.screen && document.getElementById('name').textContent.startsWith('controls')`, 'another scene');
need(await text() === screens.controls, 'another scene keeps the old text');
await run(`document.getElementById('tab-inbox').click()`);
await until(`loomen.screen && document.getElementById('name').textContent.startsWith('inbox')`, 'the changed scene');
need(await text() === changed, 'the change is lost after another scene');

await visit(`inbox~${await shorten('Text("a"')}`);
await until(`/Line 1/.test(document.getElementById('wait').textContent)`, 'telling about a broken link');
await at(8);
await type(')');
await until('Boolean(loomen.screen)', 'drawing after a broken link');
await visit(`inbox~${link.slice(6, 300)}`);
await until(`loomen.screen && !document.getElementById('fault').hidden`, 'telling about a damaged link');
need(await text() === screens.inbox, 'a damaged link does not give the original');

await visit('inbox');
await begin();
const parts = ['{', '}', '(', ')', '"', '0', '9999', '\n', ' ', '.', 'Text("a")', '-', 'VStack', '$', '\\(', 'state', '🙂'];
for (let round = 0; round < Number(rounds); round++) {
  const long = await run(`document.getElementById('field').value.length`), from = random(long + 1);
  if (random(5) === 0) await key('z', 90, { modifiers: 4, commands: ['undo'] });
  else {
    await at(from, Math.min(long, from + (random(3) ? 0 : random(12))));
    await type(parts[random(parts.length)]);
  }
  await pause(random(3) * 30);
}
await run(`(() => { const field = document.getElementById('field'); field.focus(); field.select(); })()`);
await type(screens.inbox);
await until(`loomen.screen && document.getElementById('fault').hidden && document.getElementById('wait').hidden && location.hash === '#inbox'`, 'coming back after random typing');
await pause(400);
await look(`after ${rounds} random changes`);

for (const [width, height] of [[390, 780], [800, 700], [1041, 800]]) {
  await visit('player', width, height);
  await begin();
  const [over, canvas, field] = await run(`(() => { document.getElementById('field').scrollIntoView(); const size = query => document.querySelector(query).getBoundingClientRect(); return [document.documentElement.scrollWidth - innerWidth, size('canvas').height * (size('canvas').bottom > 0), size('#field').width]; })()`);
  need(over <= 0 && canvas > 200 && field > 200, `${width}: ${over} wider than the window, the picture ${canvas}, the code ${field}`);
}
const faults = await run('faults');
for (const said of [...wrong, ...faults]) console.log(said.slice(0, 300));
finish(wrong.length || faults.length ? `failed: ${wrong.length} mistakes, ${faults.length} errors` : `ok: editing, mistakes, keys, undo, reset, links, ${rounds} random changes, 3 widths`, wrong.length || faults.length ? 1 : 0);
