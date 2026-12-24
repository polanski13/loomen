import { Area } from './area.mjs';
import { kinds } from './ops.mjs';
import { differ, renew, Score } from './score.mjs';

export const highest = 3;
const side = 512, margin = 8;
const crosses = (a, b) => a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3];

class Level {
  tiles = new Map();
  spare = [];
  fresh = [];
  pictures = [];
  known = null;

  constructor() { [this.now, this.before] = [new Score(), new Score()]; }

  open(x, y, width, range, scale) {
    if (this.width !== width || this.scale !== scale) {
      Object.assign(this, { width, scale, tall: side / scale, known: null, spare: [] });
      this.forget();
    }
    [this.now, this.before] = [this.before, this.now];
    this.now.clear();
    this.now.origin = [x, y];
    this.range = range;
  }

  close() {
    const { now, before, known, range: [from, to], width, tall, tiles, spare, fresh } = this, last = fresh.length, spoil = (low, high) => (left, top, right, bottom) => {
      if (Math.min(bottom, high) > Math.max(top, low)) fresh.push([left, Math.max(top, low), right, Math.min(bottom, high)]);
    };
    if (known && known[0] < to && known[1] > from) {
      differ(now, before, spoil(Math.max(from, known[0]), Math.min(to, known[1])));
      if (from < known[0]) fresh.push([0, from, width, known[0]]);
      if (to > known[1]) fresh.push([0, known[1], width, to]);
    } else fresh.push([0, from, width, to]);
    this.known = [from, to];
    this.pictures = now.pictures();
    for (const [at, tile] of tiles) {
      const start = at * tall;
      if (start >= to || start + tall <= from) {
        tiles.delete(at);
        if (spare.length < 4) spare.push(tile);
        continue;
      }
      for (let box = last; box < fresh.length; box++) {
        const [left, top, right, bottom] = fresh[box];
        if (top < start + tall && bottom > start) tile.area.add(left, top - start, right, bottom - start);
      }
    }
  }

  forget() { this.tiles.clear(); }

  tile(at, tools) {
    const { tiles, spare, width, scale, tall, now } = this;
    let tile = tiles.get(at);
    if (!tile) {
      tile = spare.pop() ?? { context: new OffscreenCanvas(Math.ceil(width * scale), side).getContext('2d') };
      tile.area = new Area(tile.context.canvas.width / scale, tall, scale);
      tile.area.all();
      tiles.set(at, tile);
    }
    if (!tile.area.empty) renew(now, tile.context, tile.area, at * tall, scale, tools);
    tile.area.none();
    return tile.context.canvas;
  }

  paint(context, x, y, boxes, top, bottom, tools) {
    const { tall, scale } = this, smooth = context.imageSmoothingEnabled, spans = boxes.map(box => [Math.max(box[1], top) - y, Math.min(box[3], bottom) - y]).filter(([from, to]) => to > from);
    if (!spans.length) return;
    context.imageSmoothingEnabled = false;
    for (let at = Math.floor(Math.min(...spans.map(([from]) => from)) / tall), end = Math.max(...spans.map(([, to]) => to)) / tall; at < end; at++) {
      if (!spans.some(([from, to]) => from < (at + 1) * tall && to > at * tall)) continue;
      if (!this.tiles.has(at) && !this.now.touches([-Infinity, at * tall, Infinity, (at + 1) * tall])) continue;
      const canvas = this.tile(at, tools);
      context.drawImage(canvas, x, y + at * tall, canvas.width / scale, tall);
    }
    context.imageSmoothingEnabled = smooth;
  }
}

export class Strip {
  levels = [new Level()];
  holds = [];

  open(x, y, width, range, scale) {
    Object.assign(this, { place: [x, y, width, range, scale], holds: [], above: [], deep: null });
    for (const level of this.levels) level.open(...this.place);
  }

  get now() { return this.levels[0].now; }

  score(at) {
    while (this.levels.length <= at) {
      const made = new Level();
      made.open(...this.place);
      this.levels.push(made);
    }
    return this.levels[at].now;
  }

  pick(kind, box, dx, dy) {
    const { layer, blend } = kinds, { deep, holds, above } = this;
    if (deep) {
      if (kind === blend) this.deep = null;
      return deep;
    }
    let at = 0;
    if (holds.length) {
      const own = this.within([box[0] + dx, box[1] + dy, box[2] + dx, box[3] + dy]);
      for (const hold of holds) if (hold.level >= at && crosses(hold.box, own)) at = hold.level + 1;
      for (const other of above) if (other.level > at && crosses(other.box, own)) at = other.level;
      if (at) above.push({ box: own, level: at });
    }
    const score = this.score(at);
    if (kind === layer) this.deep = score;
    return score;
  }

  hold(area, clip) {
    if (this.deep) return 0;
    const frame = this.within(clip), wide = this.within(area).map((value, k) => k < 2 ? Math.max(value - margin, frame[k]) : Math.min(value + margin, frame[k]));
    const level = [...this.holds, ...this.above].reduce((most, other) => other.level > most && crosses(other.box, wide) ? other.level : most, 0);
    if (level >= highest) return 0;
    this.holds.push({ box: wide, clip: frame, level });
    return level + 1;
  }

  close() {
    for (const level of this.levels) level.close();
    while (this.levels.length > 1 && !this.levels.at(-1).now.count && !this.levels.at(-1).fresh.length) this.levels.pop();
  }

  forget() { for (const level of this.levels) level.forget(); }

  within([left, top, right, bottom]) {
    const [x, y] = this.place;
    return [left - x, top - y, right - x, bottom - y];
  }
}
