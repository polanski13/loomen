import assert from 'node:assert/strict';
import { test } from 'node:test';
import { rounds } from './help.mjs';
import { Images } from '../images.mjs';

const counting = act => {
  const before = globalThis.OffscreenCanvas, made = [], drawn = [];
  const nothing = new Proxy({}, { get: (_, name) => name === 'drawImage' ? (...all) => drawn.push(all) : () => {}, set: () => true });
  globalThis.OffscreenCanvas = class { constructor(width, height) { Object.assign(this, { width, height }); made.push(this); } getContext() { return nothing; } };
  try { return act(made, drawn); } finally { globalThis.OffscreenCanvas = before; }
};
const picture = more => ({ width: 96, height: 96, duration: 0, tinted: new Map(), fitted: new Map(), ...more }), source = { width: 96, height: 96 }, images = new Images('', () => {});

test('a resting animated icon is coloured once, a playing one keeps its canvas', () => counting((made, drawn) => {
  const icon = picture({ lottie: {}, duration: 2 }), first = images.tint(icon, source, 'red', 0);
  for (let count = 0; count < 50; count++) assert.equal(images.tint(icon, source, 'red', 0), first);
  assert.deepEqual([made.length, drawn.length], [1, 1]);
  for (let count = 1; count < 50; count++) assert.equal(images.tint(icon, source, 'red', count / 60), first);
  assert.deepEqual([made.length, drawn.length], [1, 50]);
}));

test('a colour that stays is kept, one that only passes by costs no new canvas', () => counting((made, drawn) => {
  const icon = picture({ lottie: {} });
  for (let shade = 0; shade < 500; shade++) images.tint(icon, source, `#${shade}`, 0);
  assert.deepEqual([made.length, drawn.length, icon.tinted.size], [1, 500, 0]);
  for (let count = 0; count < 9; count++) for (const color of ['red', 'blue', 'red']) images.tint(icon, source, color, 0);
  assert.ok(made.length <= 3 && drawn.length <= 512, `${made.length} ${drawn.length}`);
}));

test('kept pictures differ by colour and size and never pile up', () => counting(() => {
  const icon = picture({ lottie: {} }), twice = (from, color) => { images.tint(icon, from, color, 0); return images.tint(icon, from, color, 0); };
  assert.equal(new Set([twice(source, 'red'), twice(source, 'blue'), twice({ width: 48, height: 48 }, 'red')]).size, 3);
  assert.equal(twice(source, 'red'), twice(source, 'red'));
  for (let shade = 0; shade < 500; shade++) twice(source, `#${shade}`);
  assert.ok(icon.tinted.size <= 48);
}));

test('a video is coloured again every time', () => counting((made, drawn) => {
  const clip = picture({ moving: true });
  for (let count = 0; count < 9; count++) images.tint(clip, source, 'red', 0);
  assert.deepEqual([made.length, drawn.length], [1, 9]);
}));

test('every way to draw a picture works at any screen scale', () => rounds(600, random => counting(() => {
  const size = random.whole(16, 400), item = picture({ width: size, height: size, duration: random.sure(0.2) ? 4 : 0, source: { width: size, height: size } }), ratio = random.pick([1, 1.25, 1.5, 2, 3]);
  const shown = [], context = { globalAlpha: 1, getTransform: () => ({ a: ratio }), save() {}, restore() {}, beginPath() {}, roundRect() {}, clip() {}, drawImage: (from, ...rest) => shown.push([from, ...rest]) };
  const [x, y, w, h] = [random.whole(-20, 400), random.whole(-20, 400), random.whole(4, 300), random.whole(4, 300)], radius = random.sure(0.5) ? random.whole(1, 20) : 0;
  images.draw(context, item, random.next(), [x, y, w, h], [x - random.whole(0, 9), y - random.whole(0, 9), w + 9, h + 9], [radius, radius, radius, radius], random.sure(0.5) ? '#112233' : null, 0.5);
  assert.equal(shown.length, 1);
  assert.equal(context.globalAlpha, 1);
  const [from, ...rest] = shown[0], place = rest.slice(-4);
  assert.ok(from && rest.every(Number.isFinite));
  assert.ok(place[0] >= x - 1 && place[1] >= y - 1 && place[0] + place[2] <= x + w + 1 && place[1] + place[3] <= y + h + 1);
})));
