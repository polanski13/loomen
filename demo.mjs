import { open, unpack } from './web/player.mjs';
import { paint } from './source.mjs';

const find = id => document.getElementById(id), root = document.documentElement, dark = matchMedia('(prefers-color-scheme: dark)');
const asked = new URLSearchParams(location.search).get('theme'), started = performance.now(), times = [];
const scenes = await (await fetch('scenes.json')).json();
const whole = async name => {
  const reply = await fetch(name);
  if (!reply.ok) throw new Error(`${name}: ${reply.status}`);
  return reply;
};
const code = WebAssembly.compileStreaming(fetch('loom.wasm')), pack = whole('scenes.bin').then(async reply => unpack(new Uint8Array(await reply.arrayBuffer())));
code.catch(() => {});
pack.catch(() => {});
let theme = asked === 'Day' || asked === 'Night' ? asked : dark.matches ? 'Night' : 'Day', scene, screen, turn = 0, made, live, shop;

const tell = text => { find('wait').textContent = text; find('wait').hidden = !text; };
const dress = next => {
  root.dataset.theme = theme = next;
  find('theme').textContent = next === 'Night' ? 'Light' : 'Dark';
  if (live) screen.dress(next);
};
const options = () => [`/fixtures/${scene.id}.loom`, '--theme', theme, '--keys'];

const close = () => {
  screen?.close();
  screen = undefined;
  live = false;
};
const start = async () => {
  const mine = turn, about = scene, drawn = made, path = `/fixtures/${about.id}.loom.bin`;
  close();
  const canvas = document.createElement('canvas'), slow = setTimeout(() => tell('Loading the engine'), 400);
  canvas.tabIndex = 0;
  canvas.setAttribute('aria-label', about.about);
  find('stage').querySelector('canvas').replaceWith(canvas);
  try {
    const module = await code, files = await pack;
    if (mine !== turn || drawn !== made) return;
    let own;
    own = await open(canvas, module, { files: name => name === path && made || files(name), options: options(), event: (kind, value) => {
      if (kind === 'frame') times.push(value);
      if (kind !== 'failed' || own !== screen) return;
      live = false;
      tell(`The scene stopped: ${value.split('\n')[0]}`);
    } });
    if (mine !== turn || drawn !== made) return own.close();
    [screen, live] = [own, true];
    tell('');
    screen.refresh();
    if (!performance.getEntriesByName('ready').length) performance.mark('ready');
  } catch (error) {
    if (mine === turn) tell(`The scene did not open: ${error.message}. Reload the page to try again.`);
  } finally { clearTimeout(slow); }
};

const redraw = bytes => {
  made = bytes;
  if (!live || !screen.reload(options())) return start();
};
const edit = async () => {
  const { workshop } = await import('./workshop.mjs');
  shop ??= workshop({ find, redraw, tell, drawn: () => live });
  return shop;
};

const show = async place => {
  const [name, changed] = place.split('~'), mine = ++turn;
  scene = scenes.find(({ id }) => id === name) ?? scenes[0];
  made = undefined;
  close();
  for (const tab of find('scenes').children) {
    const chosen = tab.id === `tab-${scene.id}`;
    tab.ariaSelected = String(chosen);
    tab.tabIndex = chosen ? 0 : -1;
  }
  find('scene').setAttribute('aria-labelledby', `tab-${scene.id}`);
  find('about').textContent = scene.about;
  if (!shop) find('name').textContent = `${scene.id}.loom, ${scene.lines} lines`;
  const source = whole(`screens/${scene.id}.loom`).then(reply => reply.text());
  if (changed || shop) {
    const work = await edit(), text = await source;
    if (mine === turn) await work.take(scene, text, changed);
    if (changed) return;
  } else source.then(text => {
    if (mine !== turn || shop) return;
    find('source').replaceChildren(...paint(text));
    find('code').scrollTop = 0;
  }, () => {});
  if (mine === turn) await start();
};

find('scenes').replaceChildren(...scenes.map(({ id, title }) => Object.assign(document.createElement('button'), { id: `tab-${id}`, type: 'button', role: 'tab', textContent: title, onclick: () => { location.hash = shop?.place(id) ?? id; } })));
for (const tab of find('scenes').children) tab.setAttribute('aria-controls', 'scene');
find('scenes').onkeydown = event => {
  const tabs = [...find('scenes').children], at = tabs.indexOf(document.activeElement), last = tabs.length - 1;
  const next = { ArrowDown: at === last ? 0 : at + 1, ArrowRight: at === last ? 0 : at + 1, ArrowUp: at ? at - 1 : last, ArrowLeft: at ? at - 1 : last, Home: 0, End: last }[event.key];
  if (next === undefined || at < 0) return;
  event.preventDefault();
  tabs[next].focus();
  tabs[next].click();
};
find('theme').onclick = () => dress(theme === 'Night' ? 'Day' : 'Night');
dark.addEventListener('change', () => { if (!asked) dress(dark.matches ? 'Night' : 'Day'); });
const copied = async (button, text) => {
  const usual = button.dataset.usual ??= button.textContent;
  await navigator.clipboard.writeText(text);
  button.textContent = 'Copied';
  setTimeout(() => { button.textContent = usual; }, 1200);
};
find('copy').onclick = () => copied(find('copy'), shop?.text ?? find('source').textContent);
find('link').onclick = async () => copied(find('link'), await shop.link());
find('edit').onclick = async () => {
  const mine = turn, text = await (await whole(`screens/${scene.id}.loom`)).text(), work = await edit();
  if (mine !== turn) return;
  await work.take(scene, text);
  work.focus();
};
addEventListener('hashchange', () => show(location.hash.slice(1)));
dress(theme);
await show(location.hash.slice(1));
setInterval(() => {
  const usual = times.splice(0).sort((a, b) => a - b), middle = usual[usual.length >> 1], [ready] = performance.getEntriesByName('ready');
  find('state').textContent = `${ready ? `Ready in ${Math.round(ready.startTime - started)} ms. ` : ''}${middle === undefined ? 'At rest, nothing is drawn.' : `${usual.length} frames a second, ${middle.toFixed(1)} ms each.`}`;
}, 1000);
globalThis.loomen = { get screen() { return screen; }, get shop() { return shop; }, scenes, show, dress };
