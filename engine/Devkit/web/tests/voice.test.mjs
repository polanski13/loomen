import assert from 'node:assert/strict';
import { test } from 'node:test';
import { rounds } from './help.mjs';
import { acts, name, read, say, shape, stops, Voice } from '../voice.mjs';

const roles = ['group', 'button', 'checkbox', 'radio', '', 'link', 'img', 'slider', 'progressbar', 'meter', 'textbox', 'searchbox', 'radiogroup', 'row', 'menuitem', 'tablist', 'tab', 'switch'];
const item = (role, box = [0, 0, 10, 10], more = {}) => ({ id: 1, part: 0, key: `${role} ${box}`, role, code: 1, x: box[0], y: box[1], w: box[2], h: box[3], label: '', value: '', help: '', press: false, tab: false, ...more });

class Text {
  nodeType = 3;
  constructor(data, parent) { Object.assign(this, { data, parent }); }
  remove() { this.parent.childNodes.splice(this.parent.childNodes.indexOf(this), 1); }
}

class Element {
  nodeType = 1;
  childNodes = [];
  parent = null;
  dataset = {};
  attributes = new Map();
  style = { cssText: '' };
  heard = {};
  constructor(page) { this.page = page; }
  get children() { return this.childNodes.filter(({ nodeType }) => nodeType === 1); }
  get parentElement() { return this.parent; }
  get firstChild() { return this.childNodes[0] ?? null; }
  get nextSibling() { return this.parent?.childNodes[this.parent.childNodes.indexOf(this) + 1] ?? null; }
  setAttribute(name, value) { this.attributes.set(name, String(value)); }
  getAttribute(name) { return this.attributes.get(name) ?? null; }
  removeAttribute(name) { this.attributes.delete(name); }
  addEventListener(kind, act) { this.heard[kind] = act; }
  contains(other) { for (let at = other; at; at = at.parent) if (at === this) return true; return false; }
  closest() { return this; }
  matches() { return true; }
  remove() {
    const all = this.parent?.childNodes;
    if (!all) return;
    all.splice(all.indexOf(this), 1);
    if (this.contains(this.page.activeElement)) this.page.activeElement = null;
    this.parent = null;
  }
  insertBefore(child, next) {
    const kept = this.page.activeElement;
    child.remove();
    if (kept === child) this.page.activeElement = null;
    this.childNodes.splice(next ? this.childNodes.indexOf(next) : this.childNodes.length, 0, child);
    child.parent = this;
  }
  prepend(text) { this.childNodes.unshift(new Text(text, this)); }
  focus() {
    const old = this.page.activeElement;
    if (old === this) return;
    this.page.activeElement = this;
    for (let at = old; at; at = at.parent) at.heard.focusout?.({ target: old });
    for (let at = this; at; at = at.parent) at.heard.focusin?.({ target: this });
  }
}

const stage = () => {
  const page = { activeElement: null, createElement: () => new Element(page) };
  globalThis.document = page;
  const canvas = Object.assign(new Element(page), { offsetLeft: 0, offsetTop: 0, clientWidth: 300, clientHeight: 400 }), done = [], state = { items: [] };
  const voice = new Voice(canvas, {
    ask: () => state.items.forEach(({ id, part, key, label, value, help, actions = [], ...info }) => { voice.node(id, part, info, label, value, help); actions.forEach(text => voice.also(text)); }),
    act: (target, action, value) => done.push([target.key, action, value]),
    ring: target => done.push(['ring', target?.key ?? null]),
    key: event => done.push(['key', event.key]), freed: () => done.push(['freed']), whole: () => done.push(['whole']), named: () => {}, settle: () => done.push(['settle']), label: 'Demo',
  });
  return { page, canvas, voice, done, show: items => { state.items = items; return voice.sync(); } };
};

const print = element => [Object.fromEntries([...element.attributes].sort()), element.style.cssText, element.childNodes.map(child => child.nodeType === 3 ? child.data : print(child))];
const press = (voice, element, key, more = {}) => {
  const event = { key, target: element, preventDefault() { event.stopped = true; }, stopPropagation() {}, ...more };
  voice.type(event);
  return Boolean(event.stopped);
};

const several = random => {
  const list = random.many(0, 24, at => ({
    ...item(random.pick(roles), [random.whole(0, 250), random.whole(0, 500), random.whole(1, 200), random.whole(1, 90)]),
    id: random.whole(1, 30), part: random.whole(0, 1), label: random.pick(['', 'Send', 'Anna', '<b>']), value: random.pick(['', '7']), help: random.pick(['', 'Now']),
    press: random.sure(0.5), tab: random.sure(0.5), disabled: random.sure(0.1), checkable: random.sure(0.2), checked: random.sure(0.5), selectable: random.sure(0.2), selected: random.sure(0.3),
    ranged: random.sure(0.5), now: random.whole(0, 9), low: 0, high: 9, field: false, focused: false, reveal: true, actions: random.pick([[], [], ['Like', 'Reply']]),
  }));
  const seen = new Set();
  return list.filter(({ id, part }) => !seen.has(`${id}:${part}`) && seen.add(`${id}:${part}`));
};
const flat = list => list.flatMap(entry => [entry, ...flat(entry.children)]);

test('a node is read from the bytes the engine writes', () => {
  const view = new DataView(new ArrayBuffer(64));
  [1, 2, 3, 4].forEach((value, at) => view.setFloat32(8 + at * 4, value, true));
  view.setUint32(24, 7, true);
  view.setUint32(28, 1 | 1 << 8 | 1 << 13, true);
  [0.4, 0, 1].forEach((value, at) => view.setFloat64(32 + at * 8, value, true));
  const { x, y, w, h, role, now, low, high, disabled, ranged, tab, press } = read(view, 8);
  assert.deepEqual([x, y, w, h, role, now, low, high, disabled, ranged, tab, press], [1, 2, 3, 4, 'slider', 0.4, 0, 1, true, true, true, false]);
});

test('every item is in the tree once and in order', () => rounds(300, random => {
  const items = several(random).map(entry => ({ ...entry, key: `${entry.id}:${entry.part}` })), kept = flat(shape(items)).filter(({ made, named }) => !made && named === undefined);
  assert.deepEqual(kept.map(({ key }) => key), items.map(({ key }) => key));
}));

test('radio buttons, tabs and menu items always get their group', () => rounds(300, random => {
  const visit = (list, role) => {
    for (const entry of list) {
      const wanted = { radio: 'radiogroup', tab: 'tablist', menuitem: 'menu' }[entry.role];
      if (wanted) assert.equal(role, wanted);
      visit(entry.children, entry.role);
    }
  };
  visit(shape(several(random).map(entry => ({ ...entry, key: `${entry.id}:${entry.part}` }))), 'group');
}));

test('Tab stops once in a group, at the chosen one', () => {
  const radio = (y, more) => item('radio', [0, y, 10, 10], { tab: true, press: true, ...more }), tree = shape([item('button', [0, 0, 10, 10], { tab: true }), radio(20), radio(40, { checked: true }), radio(60), item('link', [0, 80, 5, 5])]);
  assert.deepEqual(stops(tree), ['button 0,0,10,10', 'radio 0,40,10,10', 'link 0,80,5,5']);
  assert.deepEqual(stops(shape([radio(20), radio(40)])), ['radio 0,20,10,10']);
});

test('a control without a name takes the words on its left', () => {
  const words = (box, label) => item('', box, { label }), [, , , toggle] = name(shape([words([0, 0, 50, 10], 'Far'), words([60, 0, 30, 10], 'Sound'), words([0, 30, 50, 10], 'Below'), item('switch', [100, 0, 30, 10])]));
  assert.equal(toggle.label, 'Sound');
  assert.equal(name(shape([words([0, 30, 50, 10], 'Below'), item('switch', [100, 0, 30, 10])]))[1].label, '');
  assert.equal(name(shape([words([0, 0, 50, 10], 'Left'), item('switch', [100, 0, 30, 10], { label: 'Own' })]))[1].label, 'Own');
});

test('states are said the way browsers expect', () => {
  const heard = (role, more) => say(item(role, undefined, more));
  assert.deepEqual(heard('switch', { label: 'Sound', checkable: true, checked: true }), { role: 'switch', 'aria-label': 'Sound', 'aria-checked': 'true' });
  assert.deepEqual(heard('button', { label: 'Mute', checkable: true, checked: false }), { role: 'button', 'aria-label': 'Mute', 'aria-pressed': 'false' });
  assert.deepEqual(heard('button', { label: 'Anna', value: 'Hi', selectable: true, selected: true }), { role: 'button', 'aria-label': 'Anna, Hi', 'aria-current': 'true' });
  assert.deepEqual(heard('slider', { label: 'Volume', value: '40%', ranged: true, now: 0.4, low: 0, high: 1 }), { role: 'slider', 'aria-label': 'Volume', 'aria-valuenow': 0.4, 'aria-valuemin': 0, 'aria-valuemax': 1, 'aria-valuetext': '40%' });
  assert.deepEqual(heard('row', { label: 'Row', press: true, disabled: true, help: 'Opens' }), { role: 'button', 'aria-label': 'Row', 'aria-disabled': 'true', 'aria-description': 'Opens' });
});

test('changing the page gives the same page as starting from nothing', () => rounds(1500, random => {
  const { voice, show } = stage();
  for (let step = 0; step < 6; step++) {
    const items = several(random);
    show(items);
    const kept = print(voice.layer), clean = stage();
    clean.show(items);
    assert.deepEqual(kept, print(clean.voice.layer));
    assert.equal(voice.made.size, clean.voice.made.size);
  }
}));

test('focus stays on an item that moved or was made again', () => {
  const { page, voice, show, canvas } = stage(), button = (id, label, y) => item('button', [0, y, 40, 20], { id, label, press: true, tab: true, reveal: true });
  show([button(1, 'Anna', 0), button(2, 'Boris', 30)]);
  voice.made.get('2:0').element.focus();
  show([button(3, 'New', 0), button(1, 'Anna', 30), button(2, 'Boris', 60)]);
  assert.equal(page.activeElement?.dataset.key, '2:0');
  show([button(2, 'Boris', 0), button(3, 'New', 30), button(1, 'Anna', 60)]);
  assert.equal(page.activeElement?.dataset.key, '2:0');
  show([button(4, 'Anna', 0), button(5, 'Boris', 60)]);
  assert.equal(page.activeElement.dataset.key, '5:0');
  show([]);
  assert.equal(page.activeElement, canvas);
});

test('a list that scrolls keeps the elements that stay', () => {
  const { page, voice, show } = stage(), rows = from => Array.from({ length: 12 }, (_, at) => item('button', [0, at * 30, 40, 20], { id: from + at, label: `Row ${from + at}`, press: true, tab: true }));
  show(rows(1));
  const old = voice.made.get('9:0').element;
  let moved = 0;
  old.focus();
  const insert = voice.layer.insertBefore.bind(voice.layer);
  voice.layer.insertBefore = (child, next) => { moved++; insert(child, next); };
  show(rows(5));
  assert.equal(moved, 4);
  assert.equal(voice.made.get('9:0').element, old);
  assert.equal(page.activeElement, old);
});

test('keys press, move and leave the rest to the engine', () => {
  const { page, voice, show, done } = stage();
  show([item('button', [0, 0, 40, 20], { id: 1, press: true, tab: true }), item('slider', [0, 30, 40, 20], { id: 2, adjust: true, tab: true }),
    ...[60, 90].map((y, at) => item('radio', [0, y, 40, 20], { id: 3 + at, press: true, tab: true, checkable: true, checked: !at })), item('button', [0, 120, 40, 20], { id: 5, label: 'Off', press: true, disabled: true })]);
  const at = key => voice.made.get(key).element, said = act => { done.length = 0; const taken = act(); return [taken, ...done]; };
  assert.deepEqual(said(() => press(voice, at('1:0'), 'Enter')), [true, ['1:0', acts.press, undefined]]);
  assert.deepEqual(said(() => press(voice, at('1:0'), ' ', { repeat: true })), [true]);
  assert.deepEqual(said(() => press(voice, at('1:0'), 'ArrowDown')), [false, ['key', 'ArrowDown']]);
  assert.deepEqual(said(() => press(voice, at('1:0'), 'Tab')), [false, ['settle']]);
  assert.deepEqual(said(() => press(voice, at('2:0'), 'ArrowLeft')), [true, ['2:0', acts.down, undefined]]);
  assert.deepEqual(said(() => press(voice, at('5:0'), 'Enter')), [true]);
  at('3:0').focus();
  assert.deepEqual(said(() => press(voice, at('3:0'), 'ArrowDown')).slice(1).filter(([name, act]) => name === '4:0' && act === acts.press).length, 1);
  assert.equal(page.activeElement.dataset.key, '4:0');
});

test('a button with nothing to say and no stop is left out', () => {
  const { voice, show } = stage();
  show([item('button', [0, 0, 40, 20], { id: 1, press: true }), item('button', [0, 0, 40, 20], { id: 2, press: true, tab: true }), item('button', [0, 0, 40, 20], { id: 3, press: true, label: 'More' })]);
  assert.deepEqual([...voice.made.keys()], ['2:0', '3:0']);
});

test('actions of a row become buttons the reader can press', () => {
  const { voice, show, done } = stage();
  show([item('row', [0, 0, 40, 20], { id: 1, label: 'Song', press: true, tab: true, actions: ['Like', '', 'Share'] })]);
  assert.deepEqual(voice.layer.children.map(({ attributes }) => [attributes.get('aria-label'), attributes.get('tabindex')]), [['Song', '0'], ['Like', '-1'], ['Share', '-1']]);
  voice.press({ target: voice.layer.children[2], preventDefault() {} });
  assert.deepEqual(done, [['1:0:2', acts.named, 2]]);
});
