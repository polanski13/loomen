import assert from 'node:assert/strict';
import { test } from 'node:test';
import { enter, shut, tab } from '../keys.mjs';

const press = (act, marked, ...rest) => {
  const from = marked.indexOf('|'), last = marked.lastIndexOf('|'), to = last === from ? from : last - 1, text = marked.replaceAll('|', '');
  const change = act(text, from, to, ...rest);
  if (!change) return null;
  const made = text.slice(0, change.from) + change.put + text.slice(change.to), end = change.until ?? change.caret;
  return end === change.caret ? `${made.slice(0, end)}|${made.slice(end)}` : `${made.slice(0, change.caret)}|${made.slice(change.caret, end)}|${made.slice(end)}`;
};

test('a new line keeps the indent, and one after a bracket goes deeper', () => {
  assert.equal(press(enter, '    Text("a")|'), '    Text("a")\n    |');
  assert.equal(press(enter, '    VStack {|'), '    VStack {\n        |');
  assert.equal(press(enter, 'VStack {|}'), 'VStack {\n    |\n}');
  assert.equal(press(enter, 'state a = [ |]'), 'state a = [ \n    |\n]');
  assert.equal(press(enter, '|'), '\n|');
  assert.equal(press(enter, '    a|bc|d'), '    a\n    |d');
});

test('a closing bracket on an empty line goes back one step', () => {
  assert.equal(press(shut, '        |', '}'), '    }|');
  assert.equal(press(shut, 'VStack {\n    |', '}'), 'VStack {\n}|');
  assert.equal(press(shut, '  |', '}'), '}|');
  assert.equal(press(shut, 'Text(|', ')'), null);
  assert.equal(press(shut, '|', '}'), null);
});

test('Tab fills to the next step, and moves the selected lines', () => {
  assert.equal(press(tab, '|a', false), '    |a');
  assert.equal(press(tab, 'ab|c', false), 'ab  |c');
  assert.equal(press(tab, 'a\n|b\n\nc|\nd', false), 'a\n|    b\n\n    c|\nd');
  assert.equal(press(tab, '|b\n|c', false), '|    b|\nc');
});

test('Shift and Tab move the lines back', () => {
  assert.equal(press(tab, '        a|b', true), '    a|b');
  assert.equal(press(tab, '  a|', true), 'a|');
  assert.equal(press(tab, '\ta|', true), 'a|');
  assert.equal(press(tab, 'a|', true), null);
  assert.equal(press(tab, '|    a\n      b|', true), '|a\n  b|');
});

test('moving lines there and back changes nothing, whatever the text', () => {
  let seed = 7;
  const next = top => (seed = (seed * 48271) % 2147483647) % top, letters = ['a', '{', '}', ' ', '    ', '\n', '\n', 'я', '🙂'];
  for (let turn = 0; turn < 3000; turn++) {
    const text = Array.from({ length: 1 + next(24) }, () => letters[next(letters.length)]).join(''), from = next(text.length), to = Math.min(text.length, from + 1 + next(12));
    const there = tab(text, from, to, false);
    if (!there || there.until === undefined) continue;
    const middle = text.slice(0, there.from) + there.put + text.slice(there.to), back = tab(middle, there.caret, there.until, true);
    const last = back ? middle.slice(0, back.from) + back.put + middle.slice(back.to) : middle;
    assert.equal(last, text, JSON.stringify([text, from, to]));
  }
});
