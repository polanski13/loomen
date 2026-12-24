import { Layers } from './layers.mjs';
import { kinds } from './ops.mjs';

const head = 9, reach = 48, patience = 8, endless = 1e6, { text, image, layer, blend, row: rowed, strip } = kinds, layers = new Layers();
const near = value => Math.round(value * 1024) / 1024;
const over = (box, data, start) => data[start + 1] < box[2] && data[start + 3] > box[0] && data[start + 2] < box[3] && data[start + 4] > box[1];
const slid = ([left, top, right, bottom], dx, dy) => [left + dx, top + dy, right + dx, bottom + dy];

export class Score {
  origin = null;
  starts = [0];
  marks = [];
  things = [];
  count = 0;

  constructor(size = 8192) { this.data = new Float64Array(size); }

  clear() { this.count = this.things.length = 0; }

  room(end) {
    while (end > this.data.length) {
      const wider = new Float64Array(this.data.length * 2);
      wider.set(this.data);
      this.data = wider;
    }
  }

  put(kind, box, clip, values, thing = null) {
    const [left, top, right, bottom] = clip, from = [Math.max(box[0], left), Math.max(box[1], top), Math.min(box[2], right), Math.min(box[3], bottom)];
    if (!(from[2] > from[0] && from[3] > from[1])) return;
    const start = this.starts[this.count], end = start + head + values.length;
    this.room(end);
    const { data } = this;
    data[start] = kind;
    for (let at = 0; at < 4; at++) [data[start + 1 + at], data[start + 5 + at]] = [from[at], clip[at]];
    for (let at = 0; at < values.length; at++) data[start + head + at] = values[at];
    if (this.origin) this.settle(start, -this.origin[0], -this.origin[1]);
    this.close(end, thing);
  }

  close(end, thing) {
    this.things[this.count] = thing;
    this.starts[++this.count] = end;
    this.seal(this.count - 1);
  }

  settle(start, dx, dy) {
    const { data } = this, kind = data[start];
    for (let side = 1; side < head; side++) if (Math.abs(data[start + side]) < endless) data[start + side] = near(data[start + side] + (side % 2 ? dx : dy));
    if (kind >= layer && kind <= blend) return;
    const place = start + head + Number(kind >= text && kind < layer);
    for (const at of kind === image ? [place, place + 4] : [place]) [data[at], data[at + 1]] = [near(data[at] + dx), near(data[at + 1] + dy)];
  }

  seal(at) {
    const { data, starts, marks } = this, end = starts[at + 1];
    let mark = end - starts[at];
    for (let place = starts[at]; place < end; place++) mark = Math.imul(mark ^ data[place] * 64, 16777619);
    marks[at] = mark;
  }

  amend(at, box, thing) {
    const { data, starts, things } = this, start = starts[at];
    for (let side = 0; side < 4; side++) data[start + 1 + side] = side < 2 ? Math.max(box[side], data[start + 5 + side]) : Math.min(box[side], data[start + 5 + side]);
    things[at] = thing;
    this.seal(at);
  }

  row() {
    const { data, starts, things, count } = this, row = { data: data.slice(0, starts[count]), starts: starts.slice(0, count + 1), things, box: [Infinity, Infinity, -Infinity, -Infinity] };
    for (let at = 0; at < count; at++) for (let side = 0; side < 4; side++) row.box[side] = (side < 2 ? Math.min : Math.max)(row.box[side], data[starts[at] + 1 + side]);
    return row;
  }

  lay(row, clip, dx, dy) {
    const { data, starts, things, box } = row;
    if (this.origin) return this.put(rowed, slid(box, dx, dy), clip, [dx, dy], row);
    if (box[0] + dx >= clip[2] || box[2] + dx <= clip[0] || box[1] + dy >= clip[3] || box[3] + dy <= clip[1]) return;
    for (let at = 0; at < things.length; at++) {
      const from = starts[at], length = starts[at + 1] - from, left = Math.max(data[from + 1] + dx, clip[0]), top = Math.max(data[from + 2] + dy, clip[1]);
      const right = Math.min(data[from + 3] + dx, clip[2]), bottom = Math.min(data[from + 4] + dy, clip[3]);
      if (!(right > left && bottom > top)) continue;
      const start = this.starts[this.count], place = start + head + Number(data[from] >= text);
      this.room(start + length);
      const to = this.data;
      for (let step = 0; step < length; step++) to[start + step] = data[from + step];
      [to[start + 1], to[start + 2], to[start + 3], to[start + 4]] = [left, top, right, bottom];
      [to[start + 5], to[start + 6]] = [Math.max(data[from + 5] + dx, clip[0]), Math.max(data[from + 6] + dy, clip[1])];
      [to[start + 7], to[start + 8]] = [Math.min(data[from + 7] + dx, clip[2]), Math.min(data[from + 8] + dy, clip[3])];
      if (data[from] < layer) {
        to[place] += dx;
        to[place + 1] += dy;
      }
      if (data[from] === image) {
        to[place + 4] += dx;
        to[place + 5] += dy;
        things[at].shown = true;
      }
      this.close(start + length, things[at]);
    }
  }

  touches(box, from = 0) {
    for (let at = from; at < this.count; at++) if (over(box, this.data, this.starts[at])) return true;
    return false;
  }

  pictures(from = this, found = []) {
    from.things.forEach((thing, at) => {
      const kind = from.data[from.starts[at]];
      if (kind === image) found.push(thing); else if (kind === rowed) this.pictures(thing, found);
    });
    return found;
  }
}

const same = (now, one, before, other) => {
  if (now.marks[one] !== before.marks[other] || now.things[one] !== before.things[other]) return false;
  const from = now.starts[one], to = before.starts[other], length = now.starts[one + 1] - from;
  if (before.starts[other + 1] - to !== length) return false;
  for (let at = 0; at < length; at++) if (now.data[from + at] !== before.data[to + at]) return false;
  return true;
};

const meet = (now, one, before, other) => {
  for (let far = 1; far <= reach; far++) {
    for (let step = 0; step <= far; step++) if (one + step < now.count && other + far - step < before.count && same(now, one + step, before, other + far - step)) return [one + step, other + far - step];
  }
  return null;
};

export const differ = (now, before, spoil) => {
  const all = (score, from, to) => {
    for (let at = from; at < to; at++) spoil(...score.data.subarray(score.starts[at] + 1, score.starts[at] + 5));
  };
  let one = 0, other = 0, left = patience;
  while (one < now.count || other < before.count) {
    if (one < now.count && other < before.count && same(now, one, before, other)) {
      one++;
      other++;
      continue;
    }
    const next = left > 0 ? meet(now, one, before, other) : null, [toOne, toOther] = next ?? (left-- > 1 ? [Math.min(now.count, one + 1), Math.min(before.count, other + 1)] : [now.count, before.count]);
    all(now, one, toOne);
    all(before, other, toOther);
    [one, other] = [toOne, toOther];
  }
};

export const play = (score, context, boxes, until, scale, tools, down = 0) => {
  const { data, starts, things } = score, depth = layers.open.length;
  let cut = -1;
  const uncut = () => {
    if (cut >= 0) context.restore();
    cut = -1;
  };
  for (let at = 0; at < until; at++) {
    const start = starts[at], kind = data[start];
    if (!boxes.some(box => over(box, data, start))) continue;
    if (kind >= layer && kind <= blend) {
      uncut();
      context = layers.step(kind - layer, context, data.subarray(start + 1, start + 5));
      continue;
    }
    if (data[start + 5] <= -endless && data[start + 6] <= -endless && data[start + 7] >= endless && data[start + 8] >= endless) uncut();
    else if (cut < 0 || data[start + 5] !== data[cut] || data[start + 6] !== data[cut + 1] || data[start + 7] !== data[cut + 2] || data[start + 8] !== data[cut + 3]) {
      uncut();
      cut = start + 5;
      context.save();
      context.beginPath();
      context.rect(data[cut], data[cut + 1], data[cut + 2] - data[cut], data[cut + 3] - data[cut + 1]);
      context.clip();
    }
    if (kind === rowed) {
      const [dx, dy] = data.subarray(start + head, start + head + 2);
      context.save();
      context.translate(dx, dy);
      play(things[at], context, boxes.map(box => slid(box, -dx, -dy)), things[at].things.length, scale, tools, down + dy);
      context.restore();
    } else if (kind === strip) things[at].paint(context, data[start + head], data[start + head + 1], boxes, data[start + 2], data[start + 4], tools);
    else tools[kind](context, data, start + head, starts[at + 1], things[at], scale, down);
  }
  uncut();
  while (layers.open.length > depth) layers.drop();
};

export const renew = (score, context, area, from, scale, tools) => {
  if (area.full) {
    area.all();
    context.reset();
    context.setTransform(scale, 0, 0, scale, 0, -from * scale);
  }
  const boxes = area.boxes.map(box => slid(box, 0, from));
  if (area.full) return play(score, context, boxes, score.count, scale, tools);
  context.save();
  context.beginPath();
  for (const [left, top, right, bottom] of boxes) context.rect(left, top, right - left, bottom - top);
  context.clip();
  for (const [left, top, right, bottom] of boxes) context.clearRect(left, top, right - left, bottom - top);
  play(score, context, boxes, score.count, scale, tools);
  context.restore();
};
