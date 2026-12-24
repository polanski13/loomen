import { join } from 'node:path';
import { launch } from './chrome.mjs';
import { serve } from './serve.mjs';

const [part = 'all'] = process.argv.slice(2), chosen = name => part === 'all' || part === name;
const site = await serve(join(import.meta.dirname, '../build/demo')), { call, run, steady, finish } = await launch([], part === 'all' ? 150 : 60), wrong = [];
const pause = time => new Promise(done => setTimeout(done, time)), need = (truth, text) => { if (!truth) wrong.push(text); };
const ask = name => run(`loomen.screen.value('${name}')`);
let box = [], clock = 0;
const touch = (type, at, after = 0) => {
  clock = Math.max(clock + after, type === 'touchStart' ? Date.now() : 0);
  return call('Input.dispatchTouchEvent', { type, touchPoints: at ? [{ x: at[0], y: at[1] }] : [], timestamp: clock / 1000 });
};
const at = (x, y) => [box[0] + x, box[1] + y];
const tap = async (x, y, time = 30) => {
  await touch('touchStart', at(x, y));
  await pause(time);
  await touch('touchEnd', null, time);
  await pause(120);
};
const drag = async ([x, y], [dx, dy], { steps = 12, rest = 0 } = {}) => {
  await touch('touchStart', at(x, y));
  for (let i = 1; i <= steps; i++) await touch('touchMove', at(x + dx * i / steps, y + dy * i / steps), 16);
  await pause(rest);
  await touch('touchEnd', null, rest);
};
let turn = 0;
const visit = async (scene, width = 402, height = 715) => {
  await call('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 3, mobile: true });
  await call('Page.navigate', { url: `${site}?turn=${++turn}&theme=Night#${scene}` });
  await steady(`new Promise(done => { const look = () => location.search.includes('turn=${turn}&') && performance.getEntriesByName('ready').length ? setTimeout(done, 200) : setTimeout(look, 20); look(); })`);
  box = await run(`(() => { const { x, y, width, height } = document.querySelector('canvas').getBoundingClientRect(); return [x, y, width, height]; })()`);
};

await call('Page.enable');
await call('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });

if (chosen('list')) {
for (const [width, height] of [[402, 715], [360, 640], [430, 780], [844, 340]]) {
  await visit('inbox', width, height);
  need(box[2] > width * 0.4 && box[3] >= 400, `the scene is ${box[2]}x${box[3]} on a ${width}x${height} phone`);
  need(await run('document.documentElement.scrollWidth <= innerWidth'), `the page is wider than a ${width}x${height} phone`);
  if (height > 700) need(box[1] + box[3] <= height, `the scene ends at ${box[1] + box[3]} on a ${width}x${height} phone`);
}

await visit('inbox');
await tap(180, 90);
const first = await ask('chosen');
await tap(180, 90 + 64 * 2);
const row = await ask('chosen');
need(first === 0 && row === 2, `taps choose rows ${first} and ${row}, not 0 and 2`);
await drag([180, 330], [0, -266], { rest: 150 });
await tap(180, 90 + 64 * 2);
need(await ask('chosen') === row + 4, `after a drag by 4 rows a tap chooses ${await ask('chosen')}, not ${row + 4}`);
await drag([180, 300], [0, -200], { steps: 6 });
await pause(200);
const before = await ask('chosen');
await tap(180, 90 + 64 * 2);
need(await ask('chosen') === before, 'the tap that stops the list also chooses a row');
await pause(300);
await tap(180, 90 + 64 * 2);
const far = await ask('chosen');
need(far > before + 5, `a flick by 200 points only reaches row ${far} from ${before}`);
for (let i = 0; i < 12; i++) {
  await drag([180, 120], [0, 250], { steps: 4 });
  await pause(250);
}
await pause(1500);
await tap(180, 90);
need(await ask('chosen') === 0, `flicks to the top end at row ${await ask('chosen')}`);
await drag([180, 120], [0, 200], { rest: 100 });
await pause(900);
await tap(180, 90 + 64);
need(await ask('chosen') === 1, `after a pull at the edge a tap chooses ${await ask('chosen')}, not 1`);
need(await run('scrollY') === 0, 'the page scrolls together with the list');
await tap(box[2] / 2 - 37, box[3] - 40);
need(await ask('tab') === 1, `a tap on the glass bar gives tab ${await ask('tab')}`);
await touch('touchStart', at(180, 200));
await pause(200);
await touch('touchCancel');
await pause(100);
need(await ask('chosen') === 1, 'a cancelled touch chooses a row');

}
if (chosen('controls')) {
await visit('controls');
await drag([200, 380], [0, -330], { rest: 150 });
await drag([200, 380], [0, -110], { rest: 150 });
await run(`globalThis.seen = []; document.querySelector('canvas').addEventListener('pointercancel', event => seen.push(event.type))`);
const find = async (name, x, from, to) => {
  const old = JSON.stringify(await ask(name));
  for (let y = from; y < to; y += 14) {
    await tap(x, y);
    if (JSON.stringify(await ask(name)) !== old) return y;
  }
  return null;
};
const slider = await find('volume', 180, 20, box[3] - 10);
need(slider !== null, 'no slider under the finger');
if (slider !== null) {
  await drag([90, slider], [120, 60], { steps: 10 });
  const loud = await ask('volume');
  await drag([210, slider], [-120, 0], { steps: 10 });
  const quiet = await ask('volume');
  need(loud > quiet + 0.3, `the slider goes from ${loud} to ${quiet}`);
}
let field = null;
for (let y = slider ?? 20; field === null && y < box[3] - 10; y += 14) {
  await tap(120, y);
  if (await run(`document.activeElement.tagName === 'TEXTAREA'`)) field = y;
}
need(field !== null, 'a tap on the field does not bring the keyboard');
if (field !== null) {
  await call('Input.insertText', { text: 'Ada' });
  await pause(100);
  need(await ask('name') === 'Ada', `the field holds ${JSON.stringify(await ask('name'))}`);
  need(parseFloat(await run('getComputedStyle(document.activeElement).fontSize')) >= 16, 'a phone will zoom into the field');
}
need(!(await run('seen.length')), 'the browser takes the gesture from the screen');

}
if (chosen('scenes')) {
for (const scene of ['player', 'motion', 'photos', 'controls']) {
  await visit(scene);
  await drag([box[2] / 2, box[3] - 60], [0, -240], { steps: 8 });
  await pause(500);
  await drag([box[2] / 2, 120], [0, 240], { steps: 8 });
  await pause(500);
  for (const [x, y] of [[0.5, 0.3], [0.2, 0.5], [0.8, 0.7], [0.5, 0.92]]) await tap(box[2] * x, box[3] * y);
  need(!(await run('document.getElementById("wait").checkVisibility()')), `${scene} stops after touches`);
}
}
finish(wrong.length ? `failed: ${wrong.length} faults, ${wrong.join('; ').slice(0, 900)}` : 'ok: taps, drags, flicks, edges, the slider and the field work with a finger', wrong.length ? 1 : 0);
