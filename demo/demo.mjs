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
let theme = asked === 'Day' || asked === 'Night' ? asked : dark.matches ? 'Night' : 'Day', screen, turn = 0;

const tell = text => { find('wait').textContent = text; find('wait').hidden = !text; };
const dress = next => {
  root.dataset.theme = theme = next;
  find('theme').textContent = next === 'Night' ? 'Light' : 'Dark';
  screen?.dress(next);
};

const show = async name => {
  const scene = scenes.find(({ id }) => id === name) ?? scenes[0], mine = ++turn;
  for (const tab of find('scenes').children) {
    const chosen = tab.id === `tab-${scene.id}`;
    tab.ariaSelected = String(chosen);
    tab.tabIndex = chosen ? 0 : -1;
  }
  find('scene').setAttribute('aria-labelledby', `tab-${scene.id}`);
  find('about').textContent = scene.about;
  find('name').textContent = `${scene.id}.loom, ${scene.lines} lines`;
  whole(`screens/${scene.id}.loom`).then(reply => reply.text()).then(text => {
    if (mine !== turn) return;
    find('source').replaceChildren(...paint(text));
    find('source').scrollTop = 0;
  }, () => {});
  screen?.close();
  screen = undefined;
  const canvas = document.createElement('canvas'), slow = setTimeout(() => tell('Loading the engine, 1.2 MB'), 400);
  canvas.tabIndex = 0;
  canvas.setAttribute('aria-label', scene.about);
  find('stage').querySelector('canvas').replaceWith(canvas);
  try {
    const module = await code, files = await pack;
    if (mine !== turn) return;
    const made = await open(canvas, module, { files, options: [`/fixtures/${scene.id}.loom`, '--theme', theme, '--keys'], event: (kind, value) => {
      if (kind === 'frame') times.push(value);
      if (kind === 'failed') tell(`The scene stopped: ${value.split('\n')[0]}`);
    } });
    if (mine !== turn) return made.close();
    screen = made;
    screen.refresh();
    tell('');
    if (!performance.getEntriesByName('ready').length) performance.mark('ready');
  } catch (error) {
    if (mine === turn) tell(`The scene did not open: ${error.message}. Reload the page to try again.`);
  } finally { clearTimeout(slow); }
};

find('scenes').replaceChildren(...scenes.map(({ id, title }) => Object.assign(document.createElement('button'), { id: `tab-${id}`, type: 'button', role: 'tab', textContent: title, onclick: () => { location.hash = id; } })));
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
find('copy').onclick = async () => {
  await navigator.clipboard.writeText(find('source').textContent);
  find('copy').textContent = 'Copied';
  setTimeout(() => { find('copy').textContent = 'Copy'; }, 1200);
};
addEventListener('hashchange', () => show(location.hash.slice(1)));
dress(theme);
await show(location.hash.slice(1));
const ready = Math.round(performance.now() - started);
setInterval(() => {
  const usual = times.splice(0).sort((a, b) => a - b), middle = usual[usual.length >> 1];
  find('state').textContent = `Ready in ${ready} ms. ${middle === undefined ? 'At rest, nothing is drawn.' : `${usual.length} frames a second, ${middle.toFixed(1)} ms each.`}`;
}, 1000);
globalThis.loomen = { get screen() { return screen; }, scenes, show, dress };
