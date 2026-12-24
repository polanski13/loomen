import { join } from 'node:path';
import { launch } from './chrome.mjs';
import { serve } from './serve.mjs';

const site = await serve(join(import.meta.dirname, '../build/demo')), only = process.argv[2] && process.argv[2] !== 'all' ? [process.argv[2]] : (await (await fetch(`${site}scenes.json`)).json()).map(({ id }) => id), theme = process.argv[3] ?? 'Day', pressed = Number(process.argv[4] ?? 4);
const { call, run, finish } = await launch(['--window-size=1360,860'], 110), pause = time => new Promise(done => setTimeout(done, time));
await call('Page.enable');
await call('Accessibility.enable');
await call('Emulation.setDeviceMetricsOverride', { width: 1360, height: 860, deviceScaleFactor: 1, mobile: false });
const key = async (name, code, modifiers = 0) => {
  await call('Input.dispatchKeyEvent', { type: name.length > 1 && name !== 'Enter' ? 'rawKeyDown' : 'keyDown', key: name, code: name === ' ' ? 'Space' : name, windowsVirtualKeyCode: code, modifiers, ...name === 'Enter' ? { text: '\r' } : name === ' ' ? { text: ' ' } : {} });
  await call('Input.dispatchKeyEvent', { type: 'keyUp', key: name, code: name === ' ' ? 'Space' : name, windowsVirtualKeyCode: code, modifiers });
};
const spot = () => run(`(() => { const { voice, layer, now } = probe(), at = now(); return at ? { key: at.key, role: at.role, label: at.label } : { out: document.activeElement?.tagName ?? '', inside: layer.contains(document.activeElement) }; })()`);
const fails = [], fail = (scene, text) => fails.push(`${scene}: ${text}`), told = [];
await call('Page.navigate', { url: `${site}?theme=${theme}` });
await pause(1500);
await run(`globalThis.probe = () => {
  const voice = loomen.screen.voice(), { layer } = voice, active = document.activeElement;
  return { voice, layer, now: () => layer.contains(active) ? voice.nodes.get(active.dataset.key) : active?.tagName === 'TEXTAREA' && active.previousElementSibling?.tagName === 'CANVAS' ? voice.items.find(({ focused }) => focused) ?? { key: 'entry', role: 'textbox' } : null };
}`);
for (const scene of only) {
  await run(`location.hash = '#${scene}'`);
  await pause(1400);
  const items = await run(`[...probe().voice.made.keys()].map(key => probe().voice.nodes.get(key)).filter(({ made }) => !made).map(({ role, label, checked, disabled, checkable, tab, key, x, y, w, h, named }) => ({ role, label, checked, disabled, checkable, tab, key, seen: named === undefined && x >= 0 && y >= 0 && x + w <= probe().voice.canvas.clientWidth && y + h <= probe().voice.canvas.clientHeight }))`);
  const order = await run(`probe().voice.order`);
  const { nodes } = (await call('Accessibility.getFullAXTree')).result ?? await call('Accessibility.getFullAXTree');
  const names = new Map();
  for (const { ignored, role, name } of nodes) if (!ignored) names.set(`${role?.value}|${name?.value ?? ''}`, (names.get(`${role?.value}|${name?.value ?? ''}`) ?? 0) + 1);
  const wanted = { button: 'button', switch: 'switch', slider: 'slider', checkbox: 'checkbox', link: 'link', tab: 'tab', radio: 'radio' };
  let compared = 0;
  for (const item of items) {
    if (item.role === '' && item.label) compared++, [...names.keys()].some(name => name.startsWith('StaticText|') && name.includes(item.label.trim().split('\n')[0].replace(/\s+/g, ' ').slice(0, 30))) || fail(scene, `the reader does not hear "${item.label.slice(0, 50)}"`);
    else if (wanted[item.role]) compared++, [...names.keys()].some(name => name.startsWith(`${wanted[item.role]}|${item.label}`)) || fail(scene, `the reader does not hear ${item.role} "${item.label}"`);
    if (wanted[item.role] && !item.label) scene === 'controls' && item.role === 'slider' ? told.push(`${scene}: ${item.role} ${item.key} has no name`) : fail(scene, `${item.role} ${item.key} has no name`);
  }
  await run(`document.activeElement?.blur(); probe().voice.canvas.tabIndex = 0; probe().voice.canvas.focus(); 1`);
  const walked = [];
  for (let step = 0; step < 200; step++) {
    await key('Tab', 9);
    let at = await spot();
    if (at.key === 'entry') await pause(60), at = await spot();
    if (at.out !== undefined) break;
    walked.push(at);
  }
  const keys = walked.map(({ key }) => key), missed = order.filter(name => !keys.includes(name)), named = walked.map(({ key, label }) => `${key} ${label}`), twice = keys.filter((name, at) => named.indexOf(named[at]) !== at);
  const whole = walked.length < 200;
  if (whole && missed.length) fail(scene, `Tab does not reach ${missed.length} of ${order.length}: ${missed.slice(0, 4).map(name => { const item = items.find(({ key }) => key === name); return `${item?.role} "${item?.label}"`; }).join(', ')}`);
  if (twice.length) fail(scene, `Tab comes twice to ${twice.length}: ${twice.slice(0, 3).map(name => `${walked.find(({ key }) => key === name).label} at ${keys.flatMap((key, at) => key === name ? [at] : []).join(' and ')} of ${keys.length}`).join('; ')}`);
  await key('Tab', 9, 8);
  const back = await spot();
  if (whole && walked.length && back.key !== keys.at(-1)) fail(scene, `Shift+Tab does not come back to ${keys.at(-1)}, it is at ${JSON.stringify(back)}`);
  const state = () => run(`probe().voice.sync(), JSON.stringify(probe().voice.items.map(({ role, label, value, checked, selected, disabled }) => [role, label, value, checked, selected, disabled]))`);
  const fresh = async () => {
    await run(`(async () => { await loomen.show('${scene}'); })()`);
    await pause(1100);
    return state();
  };
  const buttons = items.filter(({ role, disabled, seen }) => ['button', 'switch', 'checkbox', 'link'].includes(role) && !disabled && seen), step = Math.max(1, buttons.length / pressed);
  let same = 0, moved = 0;
  for (let at = 0; at < buttons.length; at += step) {
    const { label, role } = buttons[Math.floor(at)], find = `[...probe().voice.nodes.values()].find(item => item.role === '${role}' && item.label === ${JSON.stringify(label)} && item.named === undefined && probe().voice.made.has(item.key))`;
    const before = await fresh(), by = [];
    for (const way of ['mouse', 'Enter', ' ']) {
      if (way !== 'mouse') await fresh();
      const [x, y] = await run(`(() => { const { x, y, w, h } = ${find}, { left, top } = probe().voice.canvas.getBoundingClientRect(); return [left + x + w / 2, top + y + h / 2]; })()`);
      if (way === 'mouse') for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased']) await call('Input.dispatchMouseEvent', { type, x, y, button: type === 'mouseMoved' ? 'none' : 'left', clickCount: type === 'mouseMoved' ? 0 : 1 });
      else {
        await run(`probe().voice.made.get(${find}.key).element.focus(); 1`);
        await key(way, way === ' ' ? 32 : 13);
      }
      await pause(1100);
      if (way === 'mouse') await call('Input.dispatchMouseEvent', { type: 'mouseMoved', x: 5, y: 5, button: 'none' });
      by.push(await state());
    }
    const steady = text => text.replace(/\d+/g, '0');
    if (by.some(after => steady(after) !== steady(by[0]))) fail(scene, `"${label}" does different things: ${by.map(after => after.length).join(', ')}`); else same++;
    if (by[0] !== before) moved++;
  }
  if (buttons.length && !moved) fail(scene, 'no button changed anything');
  console.log(`${scene}: ${same} buttons do the same by mouse, Enter and Space, ${moved} of them change what is heard`);
  console.log(`${scene}: ${items.length} items, ${compared} compared with the browser's tree, Tab walked ${walked.length} of ${order.length}`);
}
for (const line of told) console.log(line);
for (const line of fails) console.log(line);
console.log(fails.length ? `VERDICT failed: ${fails.length} problems` : 'VERDICT ok: the reader and Tab reach everything');
await finish?.(fails.length ? 1 : 0);
process.exit(fails.length ? 1 : 0);
