import { join } from 'node:path';
import { launch } from './chrome.mjs';
import { compare } from './pictures.mjs';
import { serve } from './serve.mjs';

const [names = '', rounds = '30', seed = '1', theme = 'Night'] = process.argv.slice(2), site = await serve(join(import.meta.dirname, '../build/demo'));
const { call, run, steady, finish } = await launch(['--window-size=1360,860'], 110);
let state = Number(seed);
const random = () => { state = state + 0x6d2b79f5 | 0; let t = Math.imul(state ^ state >>> 15, 1 | state); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
const pick = list => list[Math.floor(random() * list.length)], pause = time => new Promise(done => setTimeout(done, time));
await call('Emulation.setDeviceMetricsOverride', { width: 1360, height: 860, deviceScaleFactor: 2, mobile: false });
await call('Page.enable');
await call('Page.addScriptToEvaluateOnNewDocument', { source: `globalThis.faults = []; for (const kind of ['error', 'unhandledrejection']) addEventListener(kind, event => faults.push(String(event.reason?.stack ?? event.message)));` });
await call('Page.navigate', { url: `${site}?theme=${theme}` });
await steady(`new Promise(done => { const look = () => performance.getEntriesByName('ready').length ? done() : setTimeout(look, 20); look(); })`);
await run(compare);

const scenes = await run('loomen.scenes.map(({ id }) => id)'), chosen = names && names !== 'all' ? names.split(',') : scenes, wrong = [];
let pictures = 0, loose = 0;
for (const name of chosen) {
  await run(`location.hash = '${name}'; new Promise(done => { const look = () => document.getElementById('tab-${name}').ariaSelected === 'true' && loomen.screen ? setTimeout(done, 300) : setTimeout(look, 20); look(); })`);
  const [left, top, wide, tall] = await run(`(() => { const { x, y, width, height } = document.querySelector('canvas').getBoundingClientRect(); return [x, y, width, height]; })()`), done = [];
  for (let round = 0; round < Number(rounds); round++) {
    const x = left + 4 + random() * (wide - 8), y = top + 4 + random() * (tall - 8), kind = random();
    if (kind < 0.45) {
      const deltaY = Math.round((random() - 0.4) * 900);
      done.push(`wheel ${deltaY}`);
      for (let step = 0; step < 4; step++) await call('Input.dispatchMouseEvent', { type: 'mouseWheel', x, y, deltaX: 0, deltaY });
    } else if (kind < 0.85) {
      done.push(`click ${Math.round(x - left)},${Math.round(y - top)}`);
      await call('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
      for (const type of ['mousePressed', 'mouseReleased']) await call('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
    } else {
      const key = pick(['ArrowLeft', 'ArrowRight', 'Escape']);
      done.push(key);
      await run(`document.querySelector('canvas').focus()`);
      for (const type of ['keyDown', 'keyUp']) await call('Input.dispatchKeyEvent', { type, key, code: key });
    }
    await pause(pick([0, 40, 160, 500]));
    const { points, most, place, blank } = await run('compare()'), wait = await run(`document.getElementById('wait').textContent`);
    pictures++;
    if (points && points <= 4) loose += points;
    if (points > 4 || blank || wait) wrong.push(`${name}, round ${round}: ${wait || (blank ? 'a blank picture' : `${points} points differ, at most by ${most}, the first at ${place}`)}; after ${done.slice(-4).join(', ')}`);
  }
}
const faults = await run('faults');
for (const line of [...wrong, ...faults].slice(0, 8)) console.log(line.slice(0, 400));
finish(wrong.length || faults.length ? `failed: ${wrong.length} wrong pictures of ${pictures}, ${faults.length} errors` : `ok: ${pictures} pictures of ${chosen.length} scenes are the same as drawn from nothing, ${loose} loose points, 0 errors`, wrong.length || faults.length ? 1 : 0);
