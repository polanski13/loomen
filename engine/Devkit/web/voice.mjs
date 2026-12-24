const roles = ['group', 'button', 'checkbox', 'radio', '', 'link', 'img', 'slider', 'progressbar', 'meter', 'textbox', 'textbox', 'searchbox', 'textbox', 'radiogroup', 'row', 'menuitem', 'tablist', 'tab', 'switch'];
const flags = { disabled: 0, checkable: 1, checked: 2, selectable: 3, selected: 4, press: 5, menu: 6, adjust: 7, ranged: 8, field: 9, focused: 10, edit: 11, reveal: 12, tab: 13 };
const holders = new Set(['group', 'radiogroup', 'tablist']), families = { radio: 'radiogroup', tab: 'tablist', menuitem: 'menu' };
export const acts = { press: 0, menu: 1, up: 2, down: 3, focus: 4, edit: 5, reveal: 6, named: 7 };

export const read = (view, at) => {
  const [x, y, w, h] = [0, 4, 8, 12].map(offset => view.getFloat32(at + offset, true)), role = roles[view.getUint32(at + 16, true)] ?? 'group', bits = view.getUint32(at + 20, true);
  const [value, low, high] = [24, 32, 40].map(offset => view.getFloat64(at + offset, true));
  return { x, y, w, h, role, code: view.getUint32(at + 16, true), now: value, low, high, ...Object.fromEntries(Object.entries(flags).map(([name, bit]) => [name, Boolean(bits >> bit & 1)])) };
};

const holds = (box, { x, y, w, h, role }) => {
  const across = x + w / 2 >= box.x && x + w / 2 <= box.x + box.w, along = y + h / 2 >= box.y && y + h / 2 <= box.y + box.h;
  return box.role === 'tablist' && role === 'radio' ? across || along : across && along;
};

const plain = { role: 'button', code: 1, press: true };

export const shape = items => {
  const top = { children: [] }, open = [top];
  for (const item of items) {
    while (open.length > 1 && !holds(open.at(-1), item)) open.pop();
    const place = open.at(-1), entry = { ...item, children: [], ...item.role === 'radio' && place.role === 'tablist' ? { role: 'tab', checkable: false, selectable: true, selected: item.checked } : {} }, family = families[entry.role];
    const more = (item.actions ?? []).map((label, named) => ({ ...plain, id: item.id, part: item.part, x: item.x, y: item.y, w: item.w, h: item.h, key: `${item.key}:${named}`, label, named, children: [] })).filter(({ label }) => label);
    if (!family || place.role === family) place.children.push(entry);
    else {
      const last = place.children.at(-1);
      if (last?.role === family && last.made) last.children.push(entry);
      else place.children.push({ key: `${family} ${item.key}`, role: family, made: true, children: [entry] });
    }
    place.children.push(...more);
    if (holders.has(item.role) && !item.press) open.push(entry);
  }
  return top.children;
};

const keys = list => list.flatMap(({ key, children }) => [key, ...keys(children)]);

export const name = list => {
  for (const item of list) {
    name(item.children);
    if (item.label || !['checkbox', 'radio', 'switch', 'slider'].includes(item.role)) continue;
    const middle = item.y + item.h / 2, beside = list.filter(({ role, label, x, y, w, h }) => role === '' && label && x + w <= item.x && y < middle && y + h > middle);
    item.label = beside.sort((a, b) => b.x + b.w - a.x - a.w)[0]?.label ?? '';
  }
  return list;
};

export const stops = tree => {
  const found = [];
  const visit = (list, family) => {
    const chosen = family && (list.find(({ checked, selected }) => checked || selected) ?? list.find(({ tab }) => tab));
    for (const item of list) {
      if ((item.tab || item.role === 'link') && !item.disabled && (!families[item.role] || item === chosen)) found.push(item.key);
      visit(item.children, ['radiogroup', 'tablist', 'menu'].includes(item.role));
    }
  };
  visit(tree, false);
  return found;
};

export const say = item => {
  const { role, label = '', value = '', help = '' } = item, spoken = {};
  if (item.made) return { role };
  spoken.role = role === 'row' ? item.press ? 'button' : 'group' : role || null;
  const ranged = ['slider', 'progressbar', 'meter'].includes(role), field = role.endsWith('box') && role !== 'checkbox';
  if (role) spoken['aria-label'] = [label, ranged || field ? '' : value].filter(Boolean).join(', ') || null;
  if (ranged && item.ranged) Object.assign(spoken, { 'aria-valuenow': item.now, 'aria-valuemin': item.low, 'aria-valuemax': item.high });
  if (ranged && value) spoken['aria-valuetext'] = value;
  if (item.code === 11) spoken['aria-multiline'] = 'true';
  if (item.checkable) spoken[['checkbox', 'radio', 'switch'].includes(role) ? 'aria-checked' : 'aria-pressed'] = String(item.checked);
  if (item.selectable) role === 'tab' ? spoken['aria-selected'] = String(item.selected) : item.selected && (spoken['aria-current'] = 'true');
  if (item.disabled) spoken['aria-disabled'] = 'true';
  if (help) spoken['aria-description'] = help;
  return spoken;
};

const words = item => item.role === '' ? [item.label, item.value].filter(Boolean).join(', ') : item.role.endsWith('box') && item.role !== 'checkbox' ? item.value ?? '' : '';

export class Voice {
  items = [];
  nodes = new Map();
  made = new Map();
  order = [];
  asking = false;
  eager = false;
  ringed = null;

  constructor(canvas, { ask, act, ring, key, freed, whole, named, settle, label = '', role = 'group', rings = true }) {
    Object.assign(this, { canvas, ask, act, ring, key, freed, whole, named, settle, rings, stop: new AbortController() });
    this.layer = document.createElement('div');
    this.title(label, role);
    this.layer.style.cssText = 'position:absolute;opacity:0;pointer-events:none;overflow:hidden;user-select:none;contain:strict;font-size:10px;white-space:nowrap';
    const on = (kind, act) => this.layer.addEventListener(kind, act, { signal: this.stop.signal });
    on('focusin', event => this.enter(event.target));
    on('focusout', () => this.rest());
    on('click', event => this.press(event));
    on('keydown', event => this.type(event));
    on('scroll', () => this.scroll());
  }

  title(label, role) {
    if (role) this.layer.setAttribute('role', role);
    if (role === 'dialog') this.layer.setAttribute('aria-modal', 'true');
    if (label) this.layer.setAttribute('aria-label', label); else this.layer.removeAttribute('aria-label');
  }

  begin() {
    this.layer.tabIndex = -1;
    this.layer.focus({ preventScroll: true });
  }

  stand(role, at) {
    this.sync();
    const found = this.items.filter(item => item.role === role)[at];
    if (found) this.made.get(found.key).element.focus({ preventScroll: true });
  }

  node(id, part, info, label, value, help) {
    this.items.push({ ...info, id, part, key: `${id}:${part}`, label, value, help });
  }

  also(name) {
    (this.items.at(-1).actions ??= []).push(name);
  }

  sync() {
    this.items = [];
    this.eager = false;
    this.asking = true;
    try { this.ask(); } finally { this.asking = false; }
    this.items = this.items.filter(({ role, label, value, tab, actions }) => role !== 'button' && role !== 'row' || label || value || tab || actions?.some(Boolean));
    const { canvas, layer } = this, { offsetLeft: x, offsetTop: y, clientWidth: w, clientHeight: h } = canvas, held = layer.contains(document.activeElement) ? this.nodes.get(document.activeElement.dataset.key) : null;
    const tree = name(shape(this.items)), order = stops(tree), tabs = new Set(order), seen = new Set(keys(tree));
    const place = [x, y, w, h].join();
    if (place !== this.place) [layer.style.left, layer.style.top, layer.style.width, layer.style.height] = [x, y, w, h].map(value => `${value}px`), this.place = place;
    for (const [key, { element }] of this.made) if (!seen.has(key)) element.remove(), this.made.delete(key), this.nodes.delete(key);
    const visit = (list, parent, base) => {
      let last = parent.firstChild?.nodeType === 3 ? parent.firstChild : null;
      for (const item of list) {
        this.nodes.set(item.key, item);
        const element = this.dress(item, tabs, base), next = last ? last.nextSibling : parent.firstChild;
        if (element !== next) parent.insertBefore(element, next);
        last = element;
        visit(item.children, element, item.made ? base : item);
      }
    };
    visit(tree, layer, { x: 0, y: 0 });
    const heir = held && (seen.has(held.key) ? held.key : this.heir(held, order)), next = heir ? this.made.get(heir).element : canvas;
    if (held && next !== document.activeElement) next.focus({ preventScroll: true });
    this.order = order;
    canvas.tabIndex = order.length ? -1 : 0;
    return this.items.find(({ focused }) => focused);
  }

  heir(held, order) {
    const found = order.map(key => this.nodes.get(key)), same = found.filter(({ role, label }) => role === held.role && label === held.label), far = ({ x, y }) => Math.hypot(x - held.x, y - held.y);
    return (same.length ? same : found.filter(item => far(item) < 80)).sort((a, b) => far(a) - far(b))[0]?.key;
  }

  dress(item, tabs, base) {
    let known = this.made.get(item.key);
    if (!known) {
      const element = document.createElement('div');
      element.dataset.key = item.key;
      this.made.set(item.key, known = { element, said: {}, text: '', box: '' });
    }
    const { element, said } = known, spoken = say(item), text = words(item), able = tabs.has(item.key) ? '0' : item.press || item.field || item.adjust ? '-1' : null;
    if (able) spoken.tabindex = able;
    if (item.focused) Object.assign(spoken, { 'aria-hidden': 'true', tabindex: '-1' });
    for (const name of new Set([...Object.keys(said), ...Object.keys(spoken)])) {
      const next = spoken[name] ?? null;
      if ((said[name] ?? null) !== next) next === null ? element.removeAttribute(name) : element.setAttribute(name, next);
    }
    known.said = spoken;
    if (text !== known.text) {
      if (known.text) element.firstChild.remove();
      if (text) element.prepend(text);
      known.text = text;
    }
    const box = item.made ? 'position:static' : `position:absolute;left:${Math.round(item.x - base.x)}px;top:${Math.round(item.y - base.y)}px;width:${Math.round(item.w)}px;height:${Math.round(item.h)}px`;
    if (box !== known.box) element.style.cssText = known.box = box;
    return element;
  }

  enter(element) {
    const item = this.nodes.get(element.dataset.key);
    if (!item || this.leaving) return;
    if (item.field) return this.named(item), this.act(item, acts.focus), void (item.code !== 11 && element.matches(':focus-visible') && this.whole());
    this.freed();
    if (item.reveal) this.act(item, acts.reveal);
    if (this.rings && element.matches(':focus-visible')) this.ring(this.ringed = item);
  }

  scroll() {
    const { layer } = this, { scrollLeft: x, scrollTop: y, clientWidth: w, clientHeight: h } = layer;
    if (!x && !y) return;
    layer.scrollTo(0, 0);
    if (layer.contains(document.activeElement)) return;
    const middle = { x: x + w / 2, y: y + h / 2 }, seen = item => item.x >= 0 && item.y >= 0 && item.x + item.w <= w && item.y + item.h <= h;
    const far = item => Math.hypot(item.x + item.w / 2 - middle.x, item.y + item.h / 2 - middle.y);
    const found = this.items.filter(item => item.reveal && !seen(item) && far(item) < Math.max(w, h)).sort((a, b) => far(a) - far(b))[0];
    if (found) this.act(found, acts.reveal);
  }

  rest() {
    if (this.ringed) this.ring(this.ringed = null);
  }

  tap(item) {
    if (item.named === undefined) this.act(item, acts.press); else this.act(item, acts.named, item.named);
  }

  press(event) {
    const item = this.nodes.get(event.target.closest?.('[data-key]')?.dataset.key);
    if (!item || item.disabled) return;
    event.preventDefault();
    if (item.press) this.tap(item); else if (item.field) this.act(item, acts.focus);
  }

  type(event) {
    const element = event.target, item = this.nodes.get(element.dataset.key), { key } = event, plain = !event.metaKey && !event.ctrlKey && !event.altKey;
    if (key === 'Tab') return this.settle();
    if (!item) return this.key(event);
    const done = () => (event.preventDefault(), event.stopPropagation());
    if (key === 'ContextMenu' || key === 'F10' && event.shiftKey) return item.menu && (done(), this.act(item, acts.menu));
    const arrow = plain && { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[key];
    if (item.role === 'slider' && item.adjust && arrow) return done(), this.act(item, /Left|Down/.test(key) ? acts.down : acts.up);
    if (families[item.role] && arrow) return done(), this.turn(element, arrow, item.role !== 'menuitem');
    if ((key === 'Enter' || key === ' ') && plain && item.press) return done(), event.repeat || item.disabled || this.tap(item);
    this.key(event);
    if (key === 'Escape') this.canvas.focus({ preventScroll: true });
  }

  turn(element, by, press) {
    const near = [...element.parentElement.children].filter(({ dataset }) => { const item = this.nodes.get(dataset.key); return item?.role && !item.disabled && families[item.role]; });
    const next = near[(near.indexOf(element) + by + near.length) % near.length];
    next.focus({ preventScroll: true });
    if (press && next !== element) this.tap(this.nodes.get(next.dataset.key));
  }

  leave() {
    const field = this.sync(), element = field && this.made.get(field.key).element;
    if (!element) return false;
    this.leaving = true;
    element.setAttribute('tabindex', '0');
    element.removeAttribute('aria-hidden');
    element.focus({ preventScroll: true });
    this.leaving = false;
    return true;
  }

  close() {
    this.stop.abort();
    this.layer.remove();
  }
}
