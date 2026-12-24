import assert from 'node:assert/strict';
import test from 'node:test';
import { typing } from '../typing.mjs';

const split = text => [...new Intl.Segmenter(undefined, { granularity: 'grapheme' }).segment(text)].map(({ segment }) => segment);
const apply = (field, { back, text }) => split(field).slice(0, split(field).length - back).join('') + text;

test('letters that arrive one by one or together are all taken', () => {
  const field = typing();
  assert.deepEqual(field.take('a'), { back: 0, text: 'a' });
  assert.deepEqual(field.take('abc'), { back: 0, text: 'bc' });
  assert.deepEqual(field.take('abc'), { back: 0, text: '' });
  assert.deepEqual(field.take('abcc'), { back: 0, text: 'c' });
});

test('a replaced word removes the old letters first', () => {
  const field = typing();
  field.take('hello wrld');
  assert.deepEqual(field.take('hello world'), { back: 3, text: 'orld' });
});

test('an emoji is removed whole', () => {
  const field = typing();
  field.take('a\u{1F44D}\u{1F3FD}');
  assert.deepEqual(field.take('a\u{1F44D}'), { back: 1, text: '\u{1F44D}' });
  assert.deepEqual(field.take('a\u{1F44E}'), { back: 1, text: '\u{1F44E}' });
});

test('nothing before the last key or tap is removed', () => {
  const field = typing();
  field.take('one');
  field.settle();
  assert.deepEqual(field.take('onX'), { back: 0, text: 'X' });
  field.settle();
  assert.deepEqual(field.take('onXy'), { back: 0, text: 'y' });
  assert.deepEqual(field.take('onXz'), { back: 1, text: 'z' });
});

test('a letter put in the middle is only added', () => {
  const field = typing();
  field.take('abcd');
  assert.deepEqual(field.take('abXcd', 3), { back: 0, text: 'X' });
});

test('after clearing the field starts from nothing', () => {
  const field = typing();
  field.take('old');
  field.clear();
  assert.deepEqual(field.take('new'), { back: 0, text: 'new' });
});

test('4000 random edits of the end give the same text', () => {
  const pieces = ['a', 'b', ' ', 'e\u0301', '\u{1F600}', '\u{1F601}', '\u{1F44D}\u{1F3FD}', '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}', '\u0436', '\u{1F1E6}\u{1F1FA}'];
  let state = 11;
  const random = most => (state = state * 48271 % 2147483647) % most;
  for (let round = 0; round < 200; round++) {
    const field = typing();
    let now = '', shown = '';
    for (let step = 0; step < 20; step++) {
      const kept = split(now);
      now = kept.slice(0, kept.length - (random(3) ? 0 : random(4))).join('');
      for (let count = random(4); count > 0; count--) now += pieces[random(pieces.length)];
      shown = apply(shown, field.take(now));
      assert.equal(shown, now);
    }
  }
});
