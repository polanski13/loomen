import assert from 'node:assert/strict';
import { test } from 'node:test';
import { rounds } from './help.mjs';
import { edit } from '../edit.mjs';

const apply = (old, [kind, value, gone]) => {
  if (kind === 0) return old;
  if (kind === 1) return value;
  if (kind === 3) return value.flatMap(piece => (piece.length === 1 ? piece : old.slice(piece[0], piece[0] + piece[1])));
  const made = { ...old };
  for (const [key, change] of Object.entries(value)) made[key] = apply(old[key], change);
  for (const key of gone) delete made[key];
  return made;
};
const sent = value => JSON.parse(JSON.stringify(value));

test('an edit turns the old value into the new one', () => rounds(600, random => {
  const row = () => ({ id: random.whole(0, 1e6), text: random.pick(['a', 'b', '']), badge: random.pick([undefined, null, '1']) });
  let value = { head: { title: 'x', extra: 1 }, rest: random.many(0, 30, row), note: random.pick([undefined, 'n']) };
  for (let step = 0; step < 12; step++) {
    const { rest } = value, at = random.whole(0, rest.length), act = random.whole(0, 5), old = value;
    if (act === 0) value = { ...value, rest: [...rest.slice(0, at), row(), ...rest.slice(at)] };
    if (act === 1) value = { ...value, rest: rest.filter((_, place) => place !== at) };
    if (act === 2 && rest[at]) value = { ...value, rest: [{ ...rest[at], text: 'new' }, ...rest.filter((_, place) => place !== at)] };
    if (act === 3) value = { ...value, head: random.pick([{ title: 'y' }, null, value.head]), note: random.pick([undefined, 'm']) };
    if (act === 4) value = { ...value, rest: rest.toReversed() };
    if (act === 5 && rest[at]) value = { ...value, rest: [...rest, rest[at]] };
    assert.deepEqual(apply(sent(old), sent(edit(old, value))), sent(value));
  }
}));

test('moving one chat of ten thousand to the top sends one row', () => {
  const rows = Array.from({ length: 10000 }, (_, at) => ({ id: at })), moved = { id: 700, text: 'new' };
  assert.deepEqual(edit(rows, [moved, ...rows.slice(0, 700), ...rows.slice(701)]), [3, [[moved], [0, 700], [701, 9299]]]);
});
