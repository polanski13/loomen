import assert from 'node:assert/strict';
import { test } from 'node:test';
import { rounds } from './help.mjs';
import { arranged } from '../area.mjs';
import { celled, layered, parts, passes, ranked } from '../batch.mjs';

test('pieces of glass never overlap on their common sheet and take little room', () => rounds(500, random => {
  const sizes = random.many(1, 24, () => [random.whole(1, 60) * 32, random.whole(1, 12) * 32]), { places, size: [width, height] } = arranged(sizes);
  assert.equal(width, Math.max(...sizes.map(([wide]) => wide)));
  places.forEach(([x, y], at) => {
    const [wide, high] = sizes[at];
    assert.ok(x >= 0 && y >= 0 && x + wide <= width && y + high <= height);
    places.slice(at + 1).forEach(([left, top], more) => {
      const [across, down] = sizes[at + 1 + more];
      assert.ok(x >= left + across || left >= x + wide || y >= top + down || top >= y + high, 'overlap');
    });
  });
  assert.ok(height <= sizes.reduce((sum, [, high]) => sum + high, 0));
}));

test('the pieces of a chat fit in much less than one under another', () => {
  const { size } = arranged([[320, 224], [320, 224], [256, 224], [1856, 256], [320, 192]]);
  assert.deepEqual(size, [1856, 480]);
});

const meet = (a, b) => a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3];
const spread = ([left, top, wide, high]) => [left, top, left + wide, top + high];
const packed = (random, { plain = false } = {}) => {
  const wide = random.whole(8, 300), high = random.whole(8, 90), left = random.whole(-40, 900), top = random.whole(-40, 600), mips = random.whole(1, 6), step = 1 << mips - 1, up = side => Math.ceil(side / step) * step;
  const stored = [up(wide + 40), up(high + 40)], sizes = plain ? [36, 0, 0, 52] : [random.pick([0, 36]), random.pick([0, 0, 36]), random.pick([0, 0, 40]), random.pick([0, 52])];
  const number = [left, top, wide, high, 2400, 1600, left * 2, top * 2, -20, -20, ...stored, ...stored, mips, random.whole(0, 2), 0, 1, plain ? 0 : random.whole(0, 1), !plain && random.sure(0.1) ? 1 : 0, !plain && random.sure(0.2) ? 1 : 0];
  return Object.assign([1, plain ? 1 : random.pick([1, 1, 0.5]), 2, ...sizes, ...number, ...Array(332 + sizes.reduce((sum, size) => sum + size, 0)).fill(0.25)], { box: [left * 2 - 12, top * 2 - 12, (left + wide) * 2 + 12, (top + high) * 2 + 12] });
};
const tinted = () => [2, ...Array(332 + 36).fill(0.5)];
const texture = (role, wide, high, levels = 1, half = false) => {
  const key = [role, wide, high, levels, half].join(), made = known.get(key) ?? { key, size: [wide, high], steps: Array.from({ length: levels }, (_, level) => ({ key: `step ${level} of ${key}`, size: [wide >> level, high >> level] })) };
  known.set(key, made);
  return made;
};
const known = new Map();

test('the numbers of a glass are read to the last one', () => rounds(300, random => {
  const steps = random.many(1, 4, () => random.sure(0.3) ? tinted() : packed(random)), values = new Float32Array([steps.length, ...steps.flat()]), made = parts(values, [0, 0, 10, 10]);
  assert.equal(made.length, steps.length);
  assert.equal(made.reduce((sum, { scene, tint, fill, front, rim, plan }) => sum + 1 + (plan ? 27 : 0) + scene.length + tint.length + fill.length + front.length + rim.length, 1), values.length);
}));

test('glass that sees other glass is always drawn after it', () => rounds(500, random => {
  const boxes = random.many(1, 14, () => spread([random.whole(0, 60), random.whole(0, 60), random.whole(1, 30), random.whole(1, 30)])), rows = ranked(boxes, meet), row = box => rows.findIndex(some => some.includes(box));
  assert.equal(rows.flat().length, boxes.length);
  boxes.forEach((box, at) => boxes.slice(at + 1).forEach(later => { if (meet(box, later)) assert.ok(row(box) < row(later)); }));
}));

test('glass of one room waits for the glass it can see, glass of different rooms never waits', () => rounds(300, random => {
  const rooms = [[0, 0, 60, 60], [60, 0, 120, 60]], items = random.many(1, 12, () => ({ room: random.pick(rooms), reach: spread([random.whole(0, 60), random.whole(0, 60), random.whole(1, 25), random.whole(1, 25)]) })), rows = layered(items), row = one => rows.findIndex(some => some.includes(one));
  items.forEach((one, at) => items.slice(at + 1).forEach(later => { if (one.room === later.room && meet(one.reach, later.reach)) assert.ok(row(one) < row(later)); }));
  for (const room of rooms) assert.deepEqual(layered(items.filter(item => item.room === room)).flat().map(item => row(item)), items.filter(item => item.room === room).map(row).sort((a, b) => a - b));
}));

test('no pass reads what it writes, and passes of one step never cross', () => rounds(400, random => {
  known.clear();
  const pair = [texture('first', 4096, 16384), texture('second', 4096, 16384)], plain = random.sure(0.3);
  const items = random.many(1, 7, () => packed(random, { plain })).map(one => parts(new Float32Array([1, ...one]), one.box)[0]).map(item => {
    const box = item.reach.map(Math.round), room = [Math.max(0, box[0]), Math.max(0, box[1]), Math.max(1, box[2]), Math.max(1, box[3])];
    return { ...item, room, origin: [room[0], room[1]] };
  }), { places } = arranged(items.map(({ room }) => [room[2] - room[0], room[3] - room[1]])), stay = random.sure(0.5) ? [] : null, list = passes(items.map((item, at) => ({ ...item, cell: [...places[at], item.room[2] - item.room[0], item.room[3] - item.room[1]] })), pair, texture, stay), done = new Map();
  let phase = 0;
  for (const { phase: now, target, level, source, under, view, name } of list) {
    assert.ok(now >= phase, 'out of order');
    phase = now;
    assert.ok(source !== target && under !== target, `${name} reads what it writes`);
    const [wide, high] = target.size.map(side => Math.max(1, side >> level)), box = spread(view);
    assert.ok(view[0] >= 0 && view[1] >= 0 && box[2] <= wide && box[3] <= high, `${name} draws outside`);
    if (name === 'over') continue;
    const key = [now, target.key, level].join(), others = done.get(key) ?? [];
    assert.ok(!others.some(other => meet(other, box)), `${name} draws over a neighbour`);
    done.set(key, [...others, box]);
  }
  const shown = items.filter(({ reach, room }) => meet(reach, room)).length;
  if (plain) assert.deepEqual([list.filter(({ name }) => name === 'joined').length, stay?.length ?? 0, list.filter(({ name }) => name === 'over').length], [shown, stay ? shown : 0, stay ? 0 : shown]);
}));

test('a shader that works in a corner of a shared sheet never reads past its corner', () => {
  const made = celled('uniform sampler2D tex;\nvoid main() { vec4 a = textureLod(tex, uv, 1.0) + texelFetch(tex, ivec2(gl_FragCoord.xy), 0); vec2 b = vec2(textureSize(tex, 0)); }'), main = made.slice(made.indexOf('void main'));
  assert.ok(!/textureLod|textureSize|[^(]gl_FragCoord/.test(main.replaceAll('(gl_FragCoord - ', '')));
  assert.match(main, /cell\(tex, uv, 1\.0\)/);
  assert.match(main, /texelFetch\(tex, .* \+ ivec2\(from\.xy\), 0\)/);
});
