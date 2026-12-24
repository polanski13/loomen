import assert from 'node:assert/strict';
import { test } from 'node:test';
import { Grid, rounds } from './help.mjs';
import { kinds } from '../ops.mjs';
import { Score } from '../score.mjs';
import { Sheet } from '../sheet.mjs';
import { Strip } from '../tiles.mjs';

const tools = [(context, data, at) => context.ink([data[at], data[at + 1], data[at] + data[at + 2], data[at + 1] + data[at + 3]], data[at + 4])], [width, height] = [40, 60], all = 1e7;
const quad = ({ put }, [x, y, w, h], color, clip) => put([x, y, x + w, y + h], clip, [x, y, w, h, color]);
const cells = ({ context }) => [...context.cells].sort(([a], [b]) => a - b);

const withGrids = act => {
  const before = globalThis.OffscreenCanvas;
  globalThis.OffscreenCanvas = class {
    constructor(width, height) {
      Object.assign(this, { width, height, grid: new Grid() });
      this.grid.canvas = this;
    }
    getContext() { return this.grid; }
  };
  try { act(); } finally { globalThis.OffscreenCanvas = before; }
};

const even = (random, from, to) => random.whole(from / 2, to / 2) * 2;
const line = random => ({ tall: even(random, 4, 30), color: random.whole(1, 1e6), kept: random.sure(0.7), marks: random.many(0, 3, () => [even(random, -4, 36), even(random, -4, 20), even(random, 2, 20), even(random, 2, 12), random.whole(1, 1e6)]) });
const lines = rows => {
  let top = 0;
  return rows.map(row => ({ row, top: (top += row.tall) - row.tall }));
};
const drawRow = (score, { tall, color, marks }, y, clip) => {
  const to = { put: (box, clip, values) => score.put(0, box, clip, values) };
  quad(to, [0, y, width, tall], color, clip);
  for (const [x, down, w, h, color] of marks) quad(to, [x, y + down, w, h], color, clip);
};

const head = (sheet, color) => sheet.put(0, [0, 0, width, 8], [0, 0, width, height], [0, 0, width, 8, color]);
const finish = sheet => {
  sheet.changes();
  sheet.draw();
};
const direct = (rows, offset, scale, color) => {
  const sheet = new Sheet(new Grid(), tools), clip = [0, 4, width, height];
  sheet.begin(width, height, scale);
  for (const { row, top } of lines(rows)) drawRow(sheet.now, row, 4 + top - offset, clip);
  head(sheet, color);
  finish(sheet);
  return cells(sheet);
};

const record = (sheet, strip, rows, offset, range, known) => {
  const y = 4 - offset;
  sheet.open(strip, 0, y, width, range);
  for (const { row, top } of lines(rows)) {
    if (top + row.tall < range[0] - 30 || top > range[1] + 30) continue;
    if (!row.kept) {
      drawRow(sheet.now, row, y + top, [0, -all, width, all]);
      continue;
    }
    let made = known.get(row);
    if (!made) {
      sheet.lift();
      drawRow(sheet.now, row, y + top, [-all, -all, all, all]);
      known.set(row, made = { row: sheet.lower(), y: y + top });
    }
    sheet.lay(made.row, [0, -all, width, all], 0, y + top - made.y);
  }
  sheet.close();
};

test('a list on tiles is the same picture as the list drawn directly', () => withGrids(() => rounds(60, random => {
  const scale = random.pick([1, 1.5, 2]), sheet = new Sheet(new Grid(), tools), strip = new Strip(), known = new Map();
  let rows = random.many(20, 60, () => line(random)), offset = 0, range = null, color = 5;
  for (let frame = 0; frame < 40; frame++) {
    const most = Math.max(0, rows.reduce((sum, { tall }) => sum + tall, 0) - height), change = random.whole(0, 9);
    offset = Math.round(Math.max(-20, Math.min(most + 20, offset + random.whole(-40, 60) * random.pick([1, 1, 1, 12]))) * scale) / scale;
    if (change === 0) rows = rows.with(random.whole(0, rows.length - 1), line(random));
    if (change === 1) rows = [line(random), ...rows];
    if (change === 2) rows = rows.toSpliced(random.whole(0, rows.length - 1), 1);
    if (change === 3) color++;
    if (change === 4) strip.forget();
    sheet.begin(width, height, scale);
    if (change < 3 || !range || offset < range[0] || offset + height > range[1]) record(sheet, strip, rows, offset, range = [offset - random.whole(0, 80), offset + height + random.whole(0, 200)], known);
    sheet.put(kinds.strip, [0, 4, width, height], [0, 4, width, height], [0, 4 - offset], strip);
    head(sheet, color);
    finish(sheet);
    assert.deepEqual(cells(sheet), direct(rows, offset, scale, color), `frame ${frame}, change ${change}`);
    assert.equal(sheet.context.open.length, 0);
  }
})));

test('moving inside the ready part draws no rows again', () => withGrids(() => {
  const sheet = new Sheet(new Grid(), tools), strip = new Strip(), rows = Array.from({ length: 40 }, (_, at) => ({ tall: 20, color: at + 1, kept: true, marks: [] }));
  let spent = 0;
  const counted = [(...call) => { spent++; tools[0](...call); }];
  sheet.tools = counted;
  for (let offset = 0; offset < 200; offset += 7) {
    sheet.begin(width, height, 2);
    if (!offset) record(sheet, strip, rows, 0, [-100, 400], new Map());
    sheet.put(kinds.strip, [0, 4, width, height], [0, 4, width, height], [0, 4 - offset], strip);
    finish(sheet);
    if (!offset) spent = 0;
  }
  assert.ok(spent <= 14, `${spent} rows were drawn again, only a new tile may cost rows`);
}));

test('a row keeps the same place on the strip wherever the list was when it was drawn', () => rounds(200, random => {
  const place = random.whole(0, 9000) / 3, seen = [1, 2].map(() => {
    const score = new Score(64), offset = random.whole(0, 20000) / 2;
    score.origin = [0, -offset];
    score.put(0, [0, place - offset, 10, place - offset + 5], [0, -all, 40, all], [0, place - offset, 10, 5, 1]);
    return [...score.data.subarray(0, score.starts[1])];
  });
  assert.deepEqual(seen[0], seen[1]);
}));
