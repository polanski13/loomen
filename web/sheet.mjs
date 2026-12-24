import { Area } from './area.mjs';
import { kinds } from './ops.mjs';
import { differ, play, renew, Score } from './score.mjs';

export class Sheet {
  plain = false;
  strip = null;
  lifted = null;

  constructor(context, tools) {
    Object.assign(this, { context, tools, width: 0, height: 0, scale: 1, fresh: true });
    [this.now, this.before] = [new Score(), new Score()];
  }

  begin(width, height, scale) {
    const { canvas } = this.context, [wide, tall] = [Math.round(width * scale), Math.round(height * scale)];
    if (canvas.width !== wide || canvas.height !== tall || this.scale !== scale) {
      [canvas.width, canvas.height] = [wide, tall];
      Object.assign(this, { width, height, scale, fresh: true });
    }
    [this.now, this.before] = [this.before, this.now];
    this.now.count = 0;
  }

  forget() { this.fresh = true; }

  put(kind, box, clip, values, thing) { this.target(kind, box).put(kind, box, clip, values, thing); }

  lay(row, clip, dx, dy) { this.target(kinds.row, row.box, dx, dy).lay(row, clip, dx, dy); }

  target(kind, box, dx = 0, dy = 0) { return this.strip && !this.lifted ? this.strip.pick(kind, box, dx, dy) : this.now; }

  amend(at, box, thing) { this.now.amend(at, box, thing); }

  touches(box, from) { return this.now.touches(box, from); }

  lift() { [this.lifted, this.now] = [this.now, new Score(1024)]; }

  lower() {
    const row = this.now.row();
    [this.now, this.lifted] = [this.lifted, null];
    return row;
  }

  open(strip, x, y, width, range) {
    strip.open(x, y, width, range, this.scale);
    [this.strip, this.under, this.now] = [strip, this.now, strip.now];
  }

  close() {
    this.strip.close();
    [this.now, this.strip] = [this.under, null];
  }

  changes() {
    const { now, before } = this, area = this.area = new Area(this.width, this.height, this.scale);
    if (this.fresh) area.all(); else differ(now, before, (left, top, right, bottom) => area.add(left, top, right, bottom));
    for (let at = 0; at < now.count; at++) {
      const start = now.starts[at];
      if (now.data[start] !== kinds.strip) continue;
      const [left, top, right, bottom] = now.data.subarray(start + 1, start + 5), [x, y] = now.data.subarray(start + 9, start + 11), { fresh } = now.things[at];
      for (const box of fresh) area.add(Math.max(left, box[0] + x), Math.max(top, box[1] + y), Math.min(right, box[2] + x), Math.min(bottom, box[3] + y));
      fresh.length = 0;
    }
    return area;
  }

  draw() {
    this.fresh = false;
    if (!this.area.empty) renew(this.now, this.context, this.area, 0, this.scale, this.tools);
  }

  play(context, boxes, until) { play(this.now, context, boxes, until, this.scale, this.tools); }
}
