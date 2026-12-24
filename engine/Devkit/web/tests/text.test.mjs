import assert from 'node:assert/strict';
import { test } from 'node:test';
import { advance, drawn, pictured } from '../emoji.mjs';
import { Typesetter } from '../text.mjs';

const paper = fine => {
  const context = {
    font: '', letterSpacing: '0px', textRendering: '', globalAlpha: 1, drawn: [],
    measureText(text) {
      const weight = Number(/(\d+) [\d.]+px/.exec(context.font)?.[1] ?? 400), size = Number(/([\d.]+)px/.exec(context.font)[1]);
      return { width: [...text].filter(letter => letter !== '\u200b').length * size * (0.5 + (fine ? weight / 1e5 : 0)), fontBoundingBoxAscent: size, fontBoundingBoxDescent: size / 4 };
    },
    fillText(text, x, y) { context.drawn.push({ text, x, y, font: context.font }); },
    save() {}, restore() {}, translate() {}, scale() {}, fillRect() {},
  };
  return context;
};
const lay = (text, width, limit = 0, mode = 0, fine = true) => {
  const context = paper(fine), type = new Typesetter(context);
  type.begin();
  type.span(text, '.SystemUIFont', 10, 500, 0, 255, 0, 0);
  const block = type.blocks.get(type.end(width, limit, mode, 0));
  return { context, type, block, lines: block.lines.map(({ segments }) => segments.map(({ text }) => text).join('')) };
};

test('the exact weights of Apple are used only where the font has them', () => {
  assert.match(lay('a', 100).block.lines[0].segments[0].style.font, /^510 /);
  assert.match(lay('a', 100, 0, 0, false).block.lines[0].segments[0].style.font, /^500 /);
});

test('an emoji takes the place and the size it has on the Mac', () => {
  const { block, context, type } = lay('hi 🔥 ok', 500), letter = 5.051;
  assert.ok(Math.abs(block.lines[0].width - (letter * 6 + advance(10))) < 1e-6);
  type.draw(context, block, 0, 0, 0, 1, 1);
  assert.deepEqual(context.drawn.map(({ text }) => text), ['hi ', '🔥', ' ok']);
  assert.match(context.drawn[1].font, /^12\.5px/);
  assert.ok(Math.abs(context.drawn[2].x - letter * 3 - advance(10)) < 1e-6);
  assert.equal(lay('hi 🔥 ok', 500, 0, 0, false).type.pieces('🔥'), null);
});

test('emoji sizes never jump and never shrink', () => {
  for (let size = 6; size < 60; size += 0.5) {
    assert.ok(advance(size + 0.5) >= advance(size) && advance(size + 0.5) - advance(size) <= 2, `advance ${size}`);
    const [one, two] = [drawn(size), drawn(size + 0.5)];
    assert.ok(two.size >= one.size && Math.abs(two.left - one.left) < 0.1 && Math.abs(two.down - one.down) < 0.2, `place ${size}`);
  }
  assert.ok(!pictured.test('12 © #') && pictured.test('👍🏽') && pictured.test('❤️') && pictured.test('1️⃣'));
});

test('a cut in the middle or at the start keeps one line', () => {
  for (const mode of [1, 2]) assert.equal(lay('one two three four five', 50, 0, mode).lines.length, 1);
  assert.ok(lay('one two three four five', 50).lines.length > 1);
});

test('the last allowed line goes on with the text of the next paragraph', () => {
  const { lines, block } = lay('one\ntwo\n\nfour', 500, 1);
  assert.deepEqual([lines, block.truncated], [['one\u200btwo\u200b\u200bfour'], true]);
});

test('long links break after a slash and a question mark, not inside a number', () => {
  assert.deepEqual(lay('site/blog/page?from=chat', 52).lines, ['site/blog/', 'page?', 'from=chat']);
  assert.equal(lay('a 1/2', 500).lines.length, 1);
  assert.deepEqual(lay('aaaa 1/2', 30).lines, ['aaaa ', '1/2']);
});
