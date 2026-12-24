import { join } from 'node:path';
import { launch } from './chrome.mjs';
import { serve } from './serve.mjs';

const site = await serve(join(import.meta.dirname, '../build/demo')), { call, run, steady, finish } = await launch(['--window-size=1360,860'], 60), wrong = [];
const pause = time => new Promise(done => setTimeout(done, time)), need = (truth, text) => { if (!truth) wrong.push(text); };
const size = (width, height) => call('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 2, mobile: false });
const key = async (name, text) => { for (const type of ['keyDown', 'keyUp']) await call('Input.dispatchKeyEvent', { type, key: name, code: name === ' ' ? 'Space' : name, windowsVirtualKeyCode: { Escape: 27, End: 35, Home: 36, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40 }[name], ...text && type === 'keyDown' ? { text } : {} }); };
const click = async (x, y) => { await call('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y }); for (const type of ['mousePressed', 'mouseReleased']) await call('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }); };
const visit = async (query, turn) => {
  await call('Page.navigate', { url: `${site}?turn=${turn}${query}` });
  await steady(`new Promise(done => { const look = () => location.search.includes('turn=${turn}') && performance.getEntriesByName('ready').length ? setTimeout(done, 200) : setTimeout(look, 20); look(); })`);
};
const chosen = () => run(`[document.querySelector('[role=tab][aria-selected=true]').id, document.activeElement.id, location.hash, document.getElementById('name').textContent].join(' ')`);

await call('Page.enable');
await call('Page.addScriptToEvaluateOnNewDocument', { source: `globalThis.faults = []; for (const kind of ['error', 'unhandledrejection']) addEventListener(kind, event => faults.push(String(event.reason?.stack ?? event.message)));` });
await size(1360, 860);
await visit('&theme=Day#motion', 1);
need((await chosen()).startsWith('tab-motion'), `the address does not choose the scene: ${await chosen()}`);
await run(`document.querySelector('[role=tab][aria-selected=true]').focus()`);
for (const [name, scene] of [['ArrowDown', 'photos'], ['ArrowUp', 'motion'], ['End', 'controls'], ['ArrowDown', 'inbox'], ['ArrowUp', 'controls'], ['Home', 'inbox'], ['ArrowRight', 'player']]) {
  await key(name);
  await pause(250);
  const now = await chosen();
  need(now.startsWith(`tab-${scene} tab-${scene} #${scene} ${scene}.loom`), `${name} gives "${now}", not ${scene}`);
}
const text = await run(`document.getElementById('source').textContent`), file = await run(`fetch('screens/player.loom').then(reply => reply.text())`);
need(text.trim() === file.trim(), 'the source shown is not the file');
await run(`history.back(); new Promise(done => setTimeout(done, 300))`);
need((await chosen()).startsWith('tab-inbox'), `back gives ${await chosen()}`);
await run(`history.forward(); new Promise(done => setTimeout(done, 300))`);

const box = () => run(`(() => { const { x, y, width, height } = document.querySelector('canvas').getBoundingClientRect(); return [x, y, width, height]; })()`);
const ask = name => run(`JSON.stringify(loomen.screen.value('${name}'))`);
const [left, top, wide, tall] = await box();
need(await ask('open') === 'false', `the player starts as ${await ask('open')}`);
await click(left + wide / 3, top + tall - 40);
await pause(700);
need(await ask('open') === 'true', 'a click on the song does not open it');
await run(`document.querySelector('canvas').focus()`);
const before = await ask('current');
await key('ArrowRight');
await pause(500);
need(await ask('current') !== before, `the right arrow does not change the song, still ${before}`);
await key('Escape');
await pause(700);
need(await ask('open') === 'false', 'Escape does not close the song');

const shade = () => run(`(() => { const canvas = document.querySelector('canvas'), copy = new OffscreenCanvas(8, 8), context = copy.getContext('2d'); context.drawImage(canvas, 0, 0, canvas.width, canvas.height, 0, 0, 8, 8); return [...context.getImageData(0, 0, 8, 8).data].filter((v, i) => i % 4 < 3).reduce((a, b) => a + b, 0) / 192; })()`);
await run(`location.hash = 'controls'; new Promise(done => setTimeout(done, 400))`);
const day = await shade();
await run(`document.getElementById('theme').click(); new Promise(done => setTimeout(done, 400))`);
const night = await shade();
need(day - night > 90, `the theme button changes the picture from ${day.toFixed(0)} to ${night.toFixed(0)}`);
await run(`document.querySelector('canvas').parentElement.style.width = '520px'; new Promise(done => setTimeout(done, 300))`);
const [, , wider] = await box(), points = await run(`document.querySelector('canvas').width`);
need(Math.abs(points - wider * 2) <= 2 && wider > wide, `the canvas is ${points} points for ${wider} wide`);

const widths = [];
for (const width of [320, 390, 768, 1040, 1041, 1360, 1920]) {
  await size(width, width < 700 ? 780 : 860);
  for (const scene of ['inbox', 'controls']) {
    await visit(`#${scene}`, `${width}${scene}`);
    const [over, canvas, picture] = await run(`[document.documentElement.scrollWidth - innerWidth, document.querySelector('canvas').getBoundingClientRect().width, document.querySelector('canvas').width]`);
    need(over <= 0, `${width}: the page is ${over} wider than the window`);
    need(canvas >= Math.min(280, width - 40) && picture > 0, `${width}: the canvas is ${canvas} wide`);
    widths.push(width);
  }
}
const faults = await run('faults');
for (const line of [...wrong, ...faults]) console.log(line.slice(0, 300));
finish(wrong.length || faults.length ? `failed: ${wrong.length} mistakes, ${faults.length} errors` : `ok: tabs, keys, back, source, player, theme, resizing, ${widths.length} loads at 7 widths`, wrong.length || faults.length ? 1 : 0);
