import { Area } from './area.mjs';
import { kinds } from './ops.mjs';
import { differ, renew, Score } from './score.mjs';

const side = 512, edge = 12;
const crosses = (a, b) => a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3];
const inside = (a, b) => a[0] >= b[0] - edge && a[1] >= b[1] - edge && a[2] <= b[2] + edge && a[3] <= b[3] + edge;

export class Strip {
  tiles = new Map();
  spare = [];
  fresh = [];
  pictures = [];
  known = null;
  over = null;

  constructor() { [this.now, this.before] = [new Score(), new Score()]; }

  open(x, y, width, range, scale) {
    if (this.width !== width || this.scale !== scale) {
      Object.assign(this, { width, scale, tall: side / scale, known: null, spare: [] });
      this.forget();
    }
    [this.now, this.before] = [this.before, this.now];
    this.now.clear();
    Object.assign(this.now, { origin: [x, y] });
    Object.assign(this, { place: [x, y, width, range, scale], range, glasses: [], clips: [], wide: [], deep: null });
    this.over?.open(...this.place);
  }

  above() {
    if (!this.over) {
      this.over = new Strip();
      this.over.open(...this.place);
    }
    return this.over.now;
  }

  pick(kind, box, dx, dy) {
    const { layer, blend } = kinds, { deep } = this;
    if (deep) {
      if (kind === blend) this.deep = null;
      return deep;
    }
    let score = this.now;
    if (this.glasses.length) {
      const own = this.within([box[0] + dx, box[1] + dy, box[2] + dx, box[3] + dy]), glasses = this.glasses.filter(glass => crosses(glass, own));
      if (glasses.length || this.wide.some(other => crosses(other, own))) {
        score = this.above();
        if (!glasses.some(glass => inside(own, glass))) this.wide.push(own);
      }
    }
    if (kind === layer) this.deep = score;
    return score;
  }

  hold(box, clip) {
    const frame = this.within(clip), own = this.within(box).map((value, k) => k < 2 ? Math.max(value, frame[k]) : Math.min(value, frame[k]));
    if (this.deep || [...this.wide, ...this.glasses].some(other => crosses(other, own))) return false;
    this.glasses.push(own);
    this.clips.push(frame);
    return true;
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
    this.over?.close();
    if (this.over && !this.over.now.count && !this.over.fresh.length) this.over = null;
    this.pictures = [...now.pictures(), ...this.over?.pictures ?? []];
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

  forget() {
    this.tiles.clear();
    this.over?.forget();
  }

  within([left, top, right, bottom]) {
    const [x, y] = this.now.origin;
    return [left - x, top - y, right - x, bottom - y];
  }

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
