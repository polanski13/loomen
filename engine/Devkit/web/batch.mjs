import { arranged, both, meets } from './area.mjs';

const wide = 332, tail = 36, unit = 256;
const roomy = side => Math.ceil(side / unit) * unit;
const lower = (value, level) => Math.max(1, value >> level);
const lookup = `uniform vec4 from;
uniform vec4 spot;
vec4 level(sampler2D s, vec2 uv, int at) {
float part = float(1 << at);
vec2 size = max(floor(from.zw / part), vec2(1.0));
return textureLod(s, (clamp(uv * size, vec2(0.5), size - 0.5) + floor(from.xy / part)) / vec2(textureSize(s, at)), float(at));
}
vec4 cell(sampler2D s, vec2 uv, float lod) {
float deep = clamp(lod, 0.0, spot.z), low = floor(deep);
vec4 near = level(s, uv, int(low));
return deep > low ? mix(near, level(s, uv, int(low) + 1), deep - low) : near;
}
vec4 own(sampler2D s) { return texelFetch(s, ivec2(gl_FragCoord.xy), 0); }
`;

export const celled = text => text
  .replace(/\bgl_FragCoord\b/g, '(gl_FragCoord - vec4(spot.xy, 0.0, 0.0))')
  .replace(/\btextureLod\(/g, 'cell(')
  .replace(/\btextureSize\(\w+, 0\)/g, 'ivec2(from.zw)')
  .replace(/\btexelFetch\((\w+), (.*), 0\)/g, 'texelFetch($1, $2 + ivec2(from.xy), 0)')
  .replace('uniform sampler2D', () => `${lookup}uniform sampler2D`);

export const parts = (v, box) => {
  const made = [];
  let at = 1;
  const take = length => v.subarray(at, at += length);
  for (let step = 0; step < v[0]; step++) {
    if (take(1)[0] === 2) {
      made.push({ opacity: 1, scene: take(wide), tint: take(tail), fill: [], front: [], rim: [], plan: null, reach: box });
      continue;
    }
    const [opacity, cpx, ...sizes] = take(6), n = take(21), scene = take(wide), [tint, fill, front, rim] = sizes.map(take);
    const plan = {
      cpx, capOrigin: n.subarray(0, 2), capSize: [...n.subarray(2, 4)], root: n.subarray(4, 6), base: n.subarray(8, 10), stored: [...n.subarray(10, 12)], whole: [...n.subarray(12, 14)],
      mips: n[14], edge: n[15], shrinks: n[16], flips: n[17], bare: n[18], skips: n[19], half: n[20],
    };
    const seen = [n[0] * cpx, n[1] * cpx, (n[0] + n[2]) * cpx, (n[1] + n[3]) * cpx];
    made.push({ opacity, scene, tint, fill, front, rim, plan, reach: both(box, seen) });
  }
  return made;
};

export const ranked = (list, sees) => {
  const rows = [], known = new Map();
  list.forEach((one, order) => {
    const row = list.slice(0, order).reduce((row, other) => sees(other, one) ? Math.max(row, known.get(other) + 1) : row, 0);
    known.set(one, row);
    (rows[row] ??= []).push(one);
  });
  return rows;
};

export const layered = items => ranked(items, (a, b) => a.room === b.room && meets(a.reach, b.reach));

const cells = items => {
  const mips = Math.max(...items.map(({ plan }) => plan.skips ? 1 : plan.mips)), step = 1 << mips - 1, up = side => Math.ceil(side / step) * step;
  const taken = arranged(items.map(({ plan }) => plan.capSize)), deep = arranged(items.map(({ plan }) => plan.skips ? [0, 0] : plan.stored.map(up)));
  const size = ({ size }) => size.map(side => Math.max(step, roomy(side)));
  return { mips, taken: { places: taken.places, size: size(taken) }, deep: { places: deep.places, size: size(deep) } };
};

export const passes = (items, pair, texture, stay = null) => {
  const list = [];
  const add = (phase, name, target, source, more) => list.push({ phase, name, target, source, level: 0, levels: 0, values: null, scene: null, blend: false, clear: false, ...more });
  for (const half of [0, 1]) {
    const some = items.filter(({ plan }) => plan && Number(Boolean(plan.half)) === half);
    if (!some.length) continue;
    const { mips, taken, deep } = cells(some), caught = texture('taken', ...taken.size, 1, half > 0), made = some.every(({ plan }) => plan.skips) ? null : texture('pyramid', ...deep.size, mips, half > 0);
    some.forEach((item, order) => {
      const { plan, origin, cell } = item, { capOrigin, capSize, cpx, root, base, stored, whole, mips, edge, shrinks, flips, bare, skips } = plan, [cx, cy] = taken.places[order], [dx, dy] = deep.places[order];
      const box = (size, [x, y]) => ({ view: [x, y, ...size], spot: [x, y] }), all = [cx, cy, ...capSize];
      add(0, 'capture', caught, pair[0], { ...box(capSize, [cx, cy]), from: cell, whole: true, values: [...capOrigin, ...capSize, cpx, shrinks, ...root, flips, ...origin] });
      if (skips) return void Object.assign(item, { deep: caught, from: all, levels: 0 });
      Object.assign(item, { deep: made, from: [dx, dy, ...stored], levels: mips - 1 });
      const fetch = size => [...base, capSize[0] - 1, capSize[1] - 1, ...size, edge, flips, capSize[1]], place = level => [dx >> level, dy >> level];
      let level = 0;
      if (!bare) add(1, 'base', made, caught, { ...box(stored, place(0)), from: all, whole: true, values: fetch(stored), level: level++ });
      if (level < mips) {
        const size = whole.map(side => lower(side, 1));
        add(1 + level, 'blur', made, caught, { ...box(size, place(level)), from: all, whole: true, values: fetch(size), level: level++ });
      }
      for (; level < mips; level++) {
        const size = stored.map(side => lower(side, level));
        add(1 + level, 'down', made, made.steps[level - 1], { ...box(size, place(level)), from: [...place(level - 1), ...stored.map(side => lower(side, level - 1))], whole: true, values: [...size, 1 / size[0], 1 / size[1], flips], level });
      }
    });
  }
  for (const item of items) {
    const { opacity, origin, cell, reach, tint, fill, front, rim, plan } = item, scene = item.scene.slice(), spot = [cell[0], cell[1]];
    scene.set(origin, 134);
    const left = Math.max(0, Math.floor(reach[0] - origin[0])), top = Math.max(0, Math.floor(reach[1] - origin[1])), right = Math.min(cell[2], Math.ceil(reach[2] - origin[0])), bottom = Math.min(cell[3], Math.ceil(reach[3] - origin[1]));
    if (!(right > left && bottom > top)) continue;
    const own = { from: cell, spot, view: [cell[0] + left, cell[1] + top, right - left, bottom - top] };
    let now = 0;
    const turn = (phase, name, values, more = { scene }) => {
      add(phase, name, pair[1 - now], pair[now], { ...own, values, ...more });
      now = 1 - now;
    };
    const glass = { ...own, from: item.from, levels: item.levels, scene };
    const whole = plan && opacity >= 1 && rim.length > 0 && !fill.length && !front.length;
    if (whole) {
      add(20, 'joined', pair[1], item.deep, { ...glass, whole: true, under: pair[0], tints: tint, values: rim });
      now = 1;
    } else if (plan && opacity < 1) {
      const layer = texture('layer', ...pair[0].size);
      add(20, 'glass', layer, item.deep, { ...glass, clear: true });
      add(21, 'over', pair[0], layer, { ...own, values: [opacity], blend: true });
      if (front.length) {
        add(24, 'front', layer, pair[0], { ...own, scene, values: front, clear: true });
        add(25, 'over', pair[0], layer, { ...own, values: [opacity], blend: true });
      }
    } else {
      if (plan) add(20, 'glass', pair[0], item.deep, { ...glass, blend: true });
      if (tint.length) turn(22, 'tint', tint);
      if (fill.length) turn(23, 'tint', fill);
      if (front.length) {
        const source = pair[now];
        turn(24, 'over', [1], {});
        add(25, 'front', pair[now], source, { ...own, scene, values: front, blend: true });
      }
    }
    if (rim.length && !whole) turn(26, 'rim', rim);
    if (now && stay) stay.push(own.view);
    else if (now) turn(27, 'over', [1], {});
  }
  const order = new Map();
  for (const { target } of list) if (!order.has(target)) order.set(target, order.size);
  return list.sort((a, b) => a.phase - b.phase || order.get(a.target) - order.get(b.target));
};
