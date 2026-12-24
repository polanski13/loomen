import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { test } from 'node:test';
import { restore, shorten } from '../link.mjs';

const screens = new URL('../screens/', import.meta.url);

test('every screen comes back from its link and the link is short', async () => {
  for (const name of readdirSync(screens)) {
    const text = readFileSync(new URL(name, screens), 'utf8'), code = await shorten(text);
    assert.match(code, /^[\w-]+$/);
    assert.ok(code.length < 4000, `${name}: ${code.length}`);
    assert.equal(await restore(code), text);
  }
});

test('any text comes back', async () => {
  let seed = 11;
  const next = top => (seed = (seed * 48271) % 2147483647) % top;
  for (let turn = 0; turn < 300; turn++) {
    const text = String.fromCodePoint(...Array.from({ length: next(400) }, () => [32 + next(90), 10, 0x430 + next(32), 0x1f600 + next(60)][next(4)]));
    assert.equal(await restore(await shorten(text)), text);
  }
});

test('a damaged link and a huge one are refused', async () => {
  const code = await shorten('Text("a")\n'.repeat(40));
  for (const bad of ['', '~', '%%%', 'abc', code.slice(0, code.length >> 1), `A${code}`]) await assert.rejects(restore(bad), undefined, bad);
  await assert.rejects(restore(await shorten('a'.repeat(300_000))), /too long/);
});
