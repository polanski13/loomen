import assert from 'node:assert/strict';
import { test } from 'node:test';
import { Grid, rounds } from './help.mjs';
import { Area, whole } from '../area.mjs';
import { kinds, tools as real } from '../ops.mjs';
import { Sheet } from '../sheet.mjs';

const tools = [(context, data, at, end, thing) => context.ink(data.subarray(at, at + 4), data[at + 4] + (thing?.shade ?? 0))];
const [width, height] = [64, 48], quarter = value => Math.round(value * 4) / 4;
const spot = (random, w, h) => {
  const x = quarter(random.next() * w * 1.2 - w * 0.1), y = quarter(random.next() * h * 1.2 - h * 0.1);
  return [x, y, x + random.whole(1, 24), y + random.whole(1, 16)];
};
const shape = random => ({ box: spot(random, width, height), clip: random.sure(0.3) ? spot(random, width, height) : [0, 0, width, height], color: random.whole(1, 1e6), thing: random.sure(0.2) ? { shade: random.whole(1, 99) } : null });
const show = (sheet, shapes, scale) => {
  sheet.begin(width, height, scale);
  for (const { box, clip, color, thing } of shapes) sheet.put(0, box, clip, [...box, color], thing);
  sheet.area = sheet.changes();
  sheet.draw();
};
const alter = (random, shapes) => {
  const next = [...shapes];
  for (let count = random.whole(0, 3); count > 0; count--) {
    const at = random.whole(0, next.length);
    random.pick([
      () => next.splice(at, 1),
      () => next.splice(at, 0, shape(random)),
      () => { if (next[at]) next[at] = { ...next[at], color: next[at].color + 1 }; },
      () => { if (next[at]) next[at] = { ...next[at], box: next[at].box.map((side, i) => side + (i % 2 ? 1 : 0)) }; },
      () => { const [one] = next.splice(at, 1); if (one) next.push(one); },
      () => { if (next[at]) next[at] = { ...next[at], thing: { shade: random.whole(1, 99) } }; },
    ])();
  }
  return next;
};

test('drawing only what changed gives the same picture as drawing everything', () => rounds(60, random => {
  const scale = random.pick([1, 1.5, 2]), kept = new Sheet(new Grid(), tools);
  let shapes = random.many(4, 60, () => shape(random));
  for (let frame = 0; frame < 25; frame++) {
    show(kept, shapes, scale);
    const whole = new Sheet(new Grid(), tools);
    show(whole, shapes, scale);
    assert.deepEqual([...kept.context.cells].sort(([a], [b]) => a - b), [...whole.context.cells].sort(([a], [b]) => a - b), `frame ${frame}`);
    assert.equal(kept.context.open.length, 0);
    shapes = random.sure(0.05) ? random.many(0, 40, () => shape(random)) : alter(random, shapes);
  }
}));

test('a frame that changed nothing draws nothing', () => rounds(40, random => {
  const sheet = new Sheet(new Grid(), tools), shapes = random.many(1, 80, () => shape(random));
  show(sheet, shapes, 2);
  sheet.context.spent = 0;
  show(sheet, shapes, 2);
  assert.equal(sheet.context.spent, 0);
}));

test('one small change costs a small part of the picture', () => {
  const shapes = Array.from({ length: 48 }, (_, at) => ({ box: [at % 8 * 8, Math.floor(at / 8) * 8, at % 8 * 8 + 8, Math.floor(at / 8) * 8 + 8], clip: [0, 0, width, height], color: at + 1, thing: null })), sheet = new Sheet(new Grid(), tools);
  show(sheet, shapes, 1);
  sheet.context.spent = 0;
  show(sheet, shapes.with(20, { ...shapes[20], color: 999 }), 1);
  assert.ok(sheet.context.spent > 0 && sheet.context.spent < width * height / 10, `${sheet.context.spent}`);
});

test('an area covers everything added to it, in few separate boxes', () => rounds(300, random => {
  const area = new Area(400, 300, 2), added = random.many(1, 30, () => {
    const x = random.next() * 420 - 10, y = random.next() * 320 - 10;
    return [x, y, x + random.next() * 40, y + random.next() * 40];
  });
  for (const box of added) area.add(...box);
  assert.ok(area.boxes.length <= 6);
  area.boxes.forEach((one, at) => area.boxes.slice(at + 1).forEach(other => assert.ok(one[0] >= other[2] || other[0] >= one[2] || one[1] >= other[3] || other[1] >= one[3], 'boxes overlap')));
  if (area.full) return;
  for (const [left, top, right, bottom] of added) {
    const seen = [Math.max(0, left), Math.max(0, top), Math.min(400, right), Math.min(300, bottom)];
    if (seen[2] > seen[0] && seen[3] > seen[1]) assert.ok(area.boxes.some(box => box[0] <= seen[0] && box[1] <= seen[1] && box[2] >= seen[2] && box[3] >= seen[3]));
  }
}));

test('a line between two pixels goes the same way on every frame', () => rounds(2000, random => {
  const at = random.whole(-4000, 4000), noise = (random.next() - 0.5) / 100;
  assert.equal(whole(at + 0.5 + noise), at + 1);
  assert.equal(whole(at + noise), at);
}));

test('a line of a kept row stands where it would be drawn anew', () => rounds(400, random => {
  const scale = random.pick([1, 1.5, 2, 3]), all = [-1e7, -1e7, 1e7, 1e7], line = random.next() * 40, move = random.next() * 18 - 9;
  const drawn = way => {
    const seen = [], stack = [];
    let down = 0;
    const own = { canvas: { width: 0, height: 0 }, save: () => stack.push(down), restore: () => { down = stack.pop() ?? 0; }, translate: (x, y) => { down += y; } };
    const context = new Proxy(own, { get: (own, name) => own[name] ?? (() => {}), set: () => true }), type = { draw: (context, block, row, x, y) => seen.push(down + y) };
    const sheet = new Sheet(context, real({ type })), put = y => sheet.put(kinds.text, [0, y - 20, 40, y + 20], all, [0, 0, y, 1, 1, 0, 0], { shade: 0 });
    sheet.begin(64, 200, scale);
    if (way !== 'anew') sheet.lift();
    put(way === 'anew' ? line + move : line);
    const row = way === 'anew' ? null : sheet.lower();
    if (way === 'copied') sheet.lay(row, all, 0, move);
    if (way === 'moved') sheet.put(kinds.row, [0, line + move - 20, 40, line + move + 20], all, [0, move], row);
    sheet.area = sheet.changes();
    sheet.draw();
    return seen;
  };
  const [anew] = drawn('anew');
  assert.ok(Math.abs(anew * scale - Math.round(anew * scale)) < 1e-3, `${anew} is between two pixels`);
  for (const way of ['copied', 'moved']) assert.ok(Math.abs(drawn(way)[0] - anew) < 1e-3, `${way}: ${drawn(way)[0]} instead of ${anew}`);
}));
