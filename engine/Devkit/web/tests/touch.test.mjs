import assert from 'node:assert/strict';
import { test } from 'node:test';
import { coast, fingers, pace } from '../touch.mjs';

const names = ['ask', 'hold', 'abandon', 'begin', 'move', 'end', 'settle'];
const grabs = 1, vertical = 2, horizontal = 4, free = 8, waits = 16;

const rig = ({ asked = 0, room = Infinity, menu = false, stretched = false } = {}) => {
  const said = [], timers = new Set(), frames = [], state = { asked, room, menu, stretched, now: 0, said, timers };
  const finger = fingers({
    touch(kind, x, y, dx, dy) {
      said.push([names[kind], x, y, ...(names[kind] === 'move' ? [dx, dy] : [])]);
      if (names[kind] === 'ask') return state.asked;
      if (names[kind] === 'hold') return Number(state.menu);
      if (names[kind] === 'end') return Number(!state.stretched);
      if (names[kind] !== 'move') return 0;
      state.room -= Math.hypot(dx, dy);
      return Number(state.room > 0);
    },
    mouse(kind, { x, y }, clicks) { said.push([['drag', 'down', 'up'][kind], x, y, clicks]); },
    later(act, ms) {
      const timer = { act, at: state.now + ms };
      timers.add(timer);
      return () => timers.delete(timer);
    },
    frame: act => frames.push(act),
  });
  const pass = ms => {
    for (const end = state.now + ms; state.now < end;) {
      state.now += 1;
      for (const timer of [...timers]) if (timer.at <= state.now && timers.delete(timer)) timer.act();
      if (state.now % 16 === 0) for (const act of frames.splice(0)) act(state.now);
    }
  };
  const swipe = (dx, dy, steps = 6, id = 1) => {
    finger.down(id, 100, 100, state.now);
    for (let i = 1; i <= steps; i++) {
      pass(16);
      finger.move(id, 100 + dx * i / steps, 100 + dy * i / steps, state.now);
    }
  };
  const heard = () => said.splice(0).map(([name]) => name);
  return { finger, state, pass, swipe, heard, frames };
};

test('a tap presses and releases at the same point', () => {
  const { finger, state, pass } = rig();
  finger.down(1, 20, 30, 0);
  pass(40);
  finger.move(1, 24, 33, state.now);
  assert.equal(finger.up(1, 24, 33, state.now), true);
  assert.deepEqual(state.said, [['ask', 20, 30], ['down', 20, 30, 1], ['up', 20, 30, 1], ['settle', 20, 30]]);
  assert.equal(state.timers.size, 0);
});

test('a resting finger presses after a moment and lets go when it starts to scroll', () => {
  const { finger, state, pass, heard } = rig({ asked: vertical });
  finger.down(1, 0, 0, 0);
  pass(99);
  assert.deepEqual(heard(), ['ask', 'begin']);
  pass(1);
  assert.deepEqual(heard(), ['down']);
  finger.move(1, 0, -11, state.now);
  assert.deepEqual(heard(), ['abandon']);
  finger.move(1, 0, -20, state.now);
  assert.deepEqual(state.said, [['move', 0, 0, 0, -9]]);
  assert.equal(finger.up(1, 0, -20, state.now + 200), false);
  assert.deepEqual(heard(), ['move', 'end', 'settle']);
});

test('a field waits for the finger to rise', () => {
  const { finger, state, pass, heard } = rig({ asked: waits });
  finger.down(1, 0, 0, 0);
  pass(300);
  assert.deepEqual(heard(), ['ask']);
  finger.up(1, 0, 0, state.now);
  assert.deepEqual(heard(), ['down', 'up', 'settle']);
});

test('two quick taps count as a double tap, a distant one starts over', () => {
  const { finger, state, pass } = rig();
  const tap = (x, y) => {
    finger.down(1, x, y, state.now);
    finger.up(1, x, y, state.now);
    pass(150);
  };
  tap(10, 10);
  tap(24, 14);
  tap(90, 90);
  assert.deepEqual(state.said.filter(([name]) => name === 'down').map(said => said[3]), [1, 2, 1]);
});

test('a long hold opens the menu and swallows the release', () => {
  const { finger, state, pass, heard } = rig({ menu: true });
  finger.down(1, 5, 5, 0);
  pass(500);
  assert.deepEqual(heard(), ['ask', 'down', 'hold']);
  finger.move(1, 80, 80, state.now);
  assert.equal(finger.up(1, 80, 80, state.now), false);
  assert.deepEqual(heard(), ['settle']);
});

test('a slider follows the finger from the first point', () => {
  const { finger, state, heard } = rig({ asked: grabs | vertical });
  finger.down(1, 10, 10, 0);
  finger.move(1, 11, 10, 8);
  finger.move(1, 60, 40, 16);
  finger.up(1, 60, 40, 24);
  assert.deepEqual(state.said.filter(([name]) => ['down', 'drag', 'up'].includes(name)), [['down', 10, 10, 1], ['drag', 11, 10, 1], ['drag', 60, 40, 1], ['up', 60, 40, 1]]);
  assert.deepEqual(heard(), ['ask', 'begin', 'down', 'drag', 'drag', 'up', 'end', 'settle']);
});

test('scrolling keeps to the axis it started on', () => {
  for (const [asked, dx, dy, expected] of [[vertical | horizontal, 10, -120, 'y'], [vertical | horizontal, 120, 10, 'x'], [vertical | horizontal | free, 90, 90, 'both']]) {
    const { state, swipe } = rig({ asked });
    swipe(dx, dy);
    const moves = state.said.filter(([name]) => name === 'move');
    assert.ok(moves.length > 3);
    assert.equal(moves.every(([, , , x]) => x === 0), expected === 'y');
    assert.equal(moves.every(([, , , , y]) => y === 0), expected === 'x');
  }
});

test('a flick rolls on, slows down and stops', () => {
  const { finger, state, swipe, pass, heard } = rig({ asked: vertical });
  swipe(0, -240);
  finger.up(1, 100, -140, state.now);
  state.said.length = 0;
  pass(200);
  const early = state.said.map(said => -said[4]);
  pass(6000);
  const moves = state.said.filter(([name]) => name === 'move').map(said => -said[4]);
  assert.ok(early.length > 8 && moves.every((by, i) => by > 0 && (!i || by <= moves[i - 1] * 1.05)));
  const way = moves.reduce((sum, by) => sum + by, 0), speed = 240 / 96;
  assert.ok(Math.abs(way - speed / 0.002) < speed / 0.002 * 0.05, `${way}`);
  assert.equal(heard().at(-1), 'settle');
  pass(100);
  assert.deepEqual(heard(), []);
});

test('rolling stops at the edge, under a finger and after a rest', () => {
  const edge = rig({ asked: vertical, room: 400 });
  edge.swipe(0, -240);
  edge.finger.up(1, 100, -140, edge.state.now);
  edge.pass(3000);
  assert.ok(edge.state.room <= 0 && edge.state.room > -60);

  const caught = rig({ asked: vertical });
  caught.swipe(0, -240);
  caught.finger.up(1, 100, -140, caught.state.now);
  caught.pass(100);
  caught.heard();
  caught.finger.down(2, 50, 50, caught.state.now);
  caught.pass(600);
  assert.equal(caught.finger.up(2, 50, 50, caught.state.now), false);
  assert.deepEqual(caught.heard(), ['ask', 'begin', 'end', 'settle']);

  const rested = rig({ asked: vertical });
  rested.swipe(0, -240);
  rested.pass(80);
  rested.finger.up(1, 100, -140, rested.state.now);
  rested.heard();
  rested.pass(500);
  assert.deepEqual(rested.heard(), []);

  const pulled = rig({ asked: vertical, stretched: true });
  pulled.swipe(0, 240);
  pulled.finger.up(1, 100, 340, pulled.state.now);
  pulled.heard();
  pulled.pass(500);
  assert.deepEqual(pulled.heard(), []);
});

test('the page keeps the gestures the screen has no use for', () => {
  const claimed = (asked, dx, dy) => {
    const { finger } = rig({ asked });
    finger.down(1, 0, 0, 0);
    return finger.claims(dx, dy);
  };
  assert.equal(claimed(0, 0, 9), false);
  assert.equal(claimed(vertical, 9, 1), true);
  assert.equal(claimed(horizontal, 9, 1), true);
  assert.equal(claimed(horizontal, 1, 9), false);
  assert.equal(claimed(grabs, 1, 9), true);
  assert.equal(rig().finger.claims(1, 1), false);
});

test('speed comes from the last moments only', () => {
  assert.deepEqual(pace([{ x: 0, y: 0, time: 0 }], 0), { x: 0, y: 0 });
  assert.deepEqual(pace([{ x: 0, y: 0, time: 0 }, { x: 900, y: 0, time: 400 }, { x: 900, y: 50, time: 450 }], 450), { x: 0, y: 1 });
  assert.deepEqual(pace([{ x: 0, y: 0, time: 0 }, { x: 900, y: -900, time: 10 }], 10), { x: 8, y: -8 });
  const whole = coast(2, 32), half = coast(2, 16), rest = coast(half.speed, 16);
  assert.ok(Math.abs(whole.by - half.by - rest.by) < 1e-9 && Math.abs(whole.speed - rest.speed) < 1e-9);
});

test('random fingers never leave a press, a grip or a timer behind', () => {
  let seed = 7;
  const random = () => (seed = seed * 48271 % 2147483647) / 2147483647, pick = list => list[Math.floor(random() * list.length)];
  for (let round = 0; round < 3000; round++) {
    const { finger, state, pass, frames } = rig({ asked: Math.floor(random() * 32), room: random() * 2000, menu: random() < 0.3, stretched: random() < 0.3 });
    const live = new Set();
    let pressed = false, gripped = false;
    const settle = () => {
      for (const [name, ...rest] of state.said.splice(0)) {
        assert.ok(rest.every(Number.isFinite));
        if (name === 'down') { assert.ok(!pressed); pressed = true; }
        if (name === 'drag') assert.ok(pressed);
        if (name === 'up') { assert.ok(pressed); pressed = false; }
        if (name === 'abandon' || name === 'hold' && state.menu) pressed = false;
        if (name === 'begin') { assert.ok(!gripped); gripped = true; }
        if (name === 'end') { assert.ok(gripped); gripped = false; }
      }
    };
    for (let i = 0; i < 30; i++) {
      const id = pick([1, 2]), x = random() * 300, y = random() * 300;
      const act = pick(['down', 'move', 'move', 'move', 'up', 'cancel', 'wait']);
      if (act === 'down' && !live.has(id)) { live.add(id); finger.down(id, x, y, state.now); }
      if (act === 'move') finger.move(id, x, y, state.now);
      if (act === 'up' && live.delete(id)) finger.up(id, x, y, state.now);
      if (act === 'cancel' && live.delete(id)) finger.cancel(id);
      if (act === 'wait') pass(pick([4, 16, 120, 600]));
      settle();
    }
    for (const id of live) finger.cancel(id);
    settle();
    assert.ok(!pressed && !gripped && state.timers.size === 0);
    pass(6000);
    assert.equal(frames.length, 0);
  }
});
