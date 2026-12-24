const kinds = { ask: 0, hold: 1, abandon: 2, begin: 3, move: 4, end: 5, settle: 6 };
const claims = { grabs: 1, vertical: 2, horizontal: 4, free: 8, waits: 16 };
const slack = 10, pressing = 100, holding = 500, recent = 100, resting = 60, slowest = 0.02, fastest = 8, friction = 0.998;

export const pace = (trail, now) => {
  const last = trail.at(-1), first = trail.find(at => now - at.time <= recent);
  if (!first || now - last.time > resting || last.time <= first.time) return { x: 0, y: 0 };
  const speed = side => Math.max(-fastest, Math.min(fastest, (last[side] - first[side]) / (last.time - first.time)));
  return { x: speed('x'), y: speed('y') };
};

export const coast = (speed, ms) => {
  const kept = friction ** ms;
  return { by: speed * (kept - 1) / Math.log(friction), speed: speed * kept };
};

export const fingers = ({ touch, mouse, later, frame }) => {
  let one = null, run = null, taps = 0, last = { time: -Infinity, x: 0, y: 0 };
  const tell = (kind, { x, y }, dx = 0, dy = 0) => touch(kinds[kind], x, y, dx, dy);
  const still = () => { for (const stop of one?.timers ?? []) stop(); };
  const step = now => {
    if (!run) return;
    const ms = Math.min(50, Math.max(0, now - run.time)), x = coast(run.speed.x, ms), y = coast(run.speed.y, ms);
    Object.assign(run, { time: now, speed: { x: x.speed, y: y.speed } });
    const going = tell('move', run.at, x.by, y.by) && Math.hypot(x.speed, y.speed) > slowest;
    if (going) return frame(step);
    tell('settle', run.at);
    run = null;
  };
  const press = () => {
    mouse(1, one.from, taps);
    one.state = 'pressed';
  };
  const drop = () => {
    still();
    if (one.state === 'pressed' || one.state === 'grabbed') tell('abandon', one.from);
  };
  const leave = () => {
    const free = !one.rolls || tell('end', one.from);
    tell('settle', one.at);
    return free;
  };
  return {
    down(id, x, y, now) {
      if (one) return false;
      const caught = run && Math.hypot(run.speed.x, run.speed.y) > slowest * 5, from = { x, y }, asked = tell('ask', from);
      run = null;
      taps = now - last.time < 400 && Math.hypot(x - last.x, y - last.y) < 24 ? taps + 1 : 1;
      last = { time: now, x, y };
      one = { id, from, at: from, asked, state: caught ? 'caught' : 'waiting', trail: [{ x, y, time: now }], timers: [], rolls: asked & (claims.vertical | claims.horizontal) };
      if (one.rolls) tell('begin', from);
      if (asked & claims.grabs) {
        press();
        one.state = 'grabbed';
      } else if (!caught) {
        if (!(asked & claims.waits)) one.timers.push(later(press, pressing));
        one.timers.push(later(() => { if (tell('hold', from)) one.state = 'spent'; }, holding));
      }
      return true;
    },
    move(id, x, y, now) {
      if (one?.id !== id) return;
      const { from, at, asked, state } = one, dx = x - from.x, dy = y - from.y;
      one.trail = [...one.trail.filter(({ time }) => now - time <= recent), { x, y, time: now }];
      if (state === 'grabbed') mouse(0, { x, y }, 1);
      if (state === 'scrolling') tell('move', from, one.across || asked & claims.free ? x - at.x : 0, !one.across || asked & claims.free ? y - at.y : 0);
      if (state === 'waiting' || state === 'pressed' || state === 'caught') {
        if (Math.hypot(dx, dy) <= slack) return;
        drop();
        one.across = Math.abs(dx) > Math.abs(dy);
        one.state = asked & (one.across ? claims.horizontal : claims.vertical) ? 'scrolling' : 'spent';
      }
      one.at = { x, y };
    },
    up(id, x, y, now) {
      if (one?.id !== id) return false;
      still();
      const { state, asked, across, from } = one, tapped = state === 'waiting' || state === 'pressed';
      if (state === 'waiting') press();
      if (tapped || state === 'grabbed') mouse(2, tapped ? from : { x, y }, taps);
      const free = leave();
      if (state === 'scrolling' && free) {
        const speed = pace(one.trail, now);
        if (!(asked & claims.free)) speed[across ? 'y' : 'x'] = 0;
        if (Math.hypot(speed.x, speed.y) > slowest * 5) {
          run = { at: from, speed, time: now };
          frame(step);
        }
      }
      one = null;
      return tapped;
    },
    cancel(id) {
      if (one?.id !== id) return;
      drop();
      leave();
      one = null;
    },
    claims(x, y) {
      if (!one) return false;
      const { asked, state, from } = one;
      if (asked & (claims.grabs | claims.vertical | claims.free) || state === 'scrolling') return true;
      return Boolean(asked & claims.horizontal) && Math.abs(x - from.x) > Math.abs(y - from.y);
    },
    stop() {
      still();
      one = run = null;
    },
  };
};
