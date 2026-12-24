import assert from 'node:assert/strict';
import { test } from 'node:test';
import { rounds } from './help.mjs';
import { arranged } from '../area.mjs';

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
