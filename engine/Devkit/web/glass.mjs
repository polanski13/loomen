import { arranged } from './area.mjs';
import { kinds } from './ops.mjs';
import { stage } from './stage.mjs';

const spread = 16, step = 32, most = 24;
const holds = (a, b) => a[0] <= b[0] && a[1] <= b[1] && a[2] >= b[2] && a[3] >= b[3];
const both = (a, b) => [Math.min(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[2], b[2]), Math.max(a[3], b[3])];
const crosses = (a, b) => a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3];
const rounded = ([left, top, right, bottom]) => [Math.floor(left / step) * step, Math.floor(top / step) * step, Math.ceil(right / step) * step, Math.ceil(bottom / step) * step];
const equal = (a, b) => a.length === b.length && a.every((value, at) => value === b[at]);
const roomy = (room, need) => holds(room, need) && !room.some((side, at) => Math.abs(side - need[at]) > step * 2);

export class Glass {
  constructor(sheet, changed, under = () => null) {
    Object.assign(this, { sheet, under, groups: [], before: [] });
    this.plate = new OffscreenCanvas(1, 1).getContext('2d');
    stage.listeners.add(changed);
    this.close = () => stage.listeners.delete(changed);
  }

  get ready() { return stage.ready; }

  begin() { [this.before, this.groups] = [this.groups, []]; }

  add(v, cut) {
    if (!this.ready) return false;
    if (this.sheet.lifted || this.sheet.strip) return this.missed = true;
    const { sheet, groups } = this, { scale } = sheet, clip = cut.map(side => Math.round(side * scale) / scale), [x, y, width, height, lens] = v, out = Math.round(spread * scale), need = [Math.max(0, x - out), Math.max(0, y - out), x + width + out, y + height + out];
    const last = groups.at(-1), values = v.slice(5);
    if (last && !lens && !last.lens && equal(last.clip, clip) && need[1] < last.need[3] && need[3] > last.need[1] && !sheet.touches(this.place(need), last.at + 1)) {
      last.need = both(last.need, need);
      last.values.push(values);
      return true;
    }
    if (groups.length >= most) return false;
    const at = sheet.now.count;
    sheet.put(kinds.glass, this.place(need), clip, []);
    if (sheet.now.count > at) groups.push({ at, need, clip, lens, values: [values], turn: stage.turn, made: null, x: 0, y: 0 });
    return true;
  }

  place(box) { return box.map(side => side / this.sheet.scale); }

  settle() {
    this.groups.forEach((group, order) => {
      const old = this.before[order], room = old && roomy(old.room, group.need) ? old.room : rounded(group.need);
      const kept = old && old.turn === group.turn && equal(old.room, room) && old.values.length === group.values.length && old.values.every((values, at) => equal(values, group.values[at]));
      const settled = this.groups[order] = Object.assign(kept ? old : group, { at: group.at, need: group.need, clip: group.clip, room });
      this.sheet.amend(group.at, this.place(room), settled);
    });
  }

  render() {
    const { groups, sheet: { area } } = this, touched = new Set();
    for (let more = groups.length > 0; more;) {
      more = false;
      if (area.full) area.all();
      for (const group of groups) {
        if (touched.has(group) || !area.meets(this.place(group.room))) continue;
        touched.add(group);
        area.add(...this.place(group.room));
        more = true;
      }
    }
    if (!touched.size || !this.ready) return;
    const rows = [];
    groups.forEach((group, order) => {
      if (!touched.has(group)) return;
      group.row = groups.slice(0, order).reduce((row, other) => touched.has(other) && crosses(other.room, group.room) ? Math.max(row, other.row + 1) : row, 0);
      (rows[group.row] ??= []).push(group);
    });
    const plans = rows.map(row => arranged(row.map(({ room: [left, top, right, bottom] }) => [right - left, bottom - top])));
    stage.begin([Math.max(...plans.map(({ size: [width] }) => width)), plans.reduce((sum, { size: [, height] }) => sum + height, 0)]);
    plans.reduce((down, { places, size }, order) => {
      this.bake(rows[order], places, size, down);
      return down + size[1];
    }, 0);
  }

  bake(row, places, whole, down) {
    const { sheet, plate } = this, { scale } = sheet, below = this.under();
    if (plate.canvas.width < whole[0] || plate.canvas.height < whole[1]) [plate.canvas.width, plate.canvas.height] = whole.map((side, at) => Math.max(Math.ceil(side / 128) * 128, [plate.canvas.width, plate.canvas.height][at]));
    else plate.reset();
    row.forEach(({ room, at }, order) => {
      const [left, top, right, bottom] = room, [x, y] = places[order];
      plate.save();
      plate.beginPath();
      plate.rect(x, y, right - left, bottom - top);
      plate.clip();
      if (below) plate.drawImage(below.canvas, x - left - below.x, y - top - below.y);
      plate.setTransform(scale, 0, 0, scale, x - left, y - top);
      sheet.play(plate, [this.place(room)], at);
      plate.restore();
    });
    const sheets = stage.texture('sheet', plate.canvas.width, plate.canvas.height);
    stage.upload(sheets, plate.canvas, whole);
    row.forEach((group, order) => {
      const [left, top, right, bottom] = group.room, size = [right - left, bottom - top], [x, y] = places[order], pair = [stage.texture('first', ...size), stage.texture('second', ...size)];
      stage.copy(sheets, [x, y], pair[0], size);
      stage.place(group.values.reduce((pair, values) => stage.steps(values, pair, [left, top], size), pair)[0], size, [x, y + down]);
      Object.assign(group, { made: stage.canvas, x, y: y + down });
    });
  }

  draw() {
    this.render();
    this.sheet.draw();
    for (const group of this.groups) group.made = null;
  }

  refresh() {
    const { sheet, groups } = this;
    if (!groups.length || !this.ready || sheet.fresh) return false;
    sheet.area.none();
    for (const { room } of groups) sheet.area.add(...this.place(room));
    this.draw();
    return true;
  }
}
