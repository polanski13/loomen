globalThis.OffscreenCanvas ??= class {
  getContext() { return { measureText: text => ({ width: text.length * 7 }) }; }
};

export const random = seed => {
  let state = seed * 48271 % 2147483647 || 1;
  const next = () => (state = state * 48271 % 2147483647) / 2147483647;
  const whole = (from, to) => from + Math.floor(next() * (to - from + 1));
  return { next, whole, pick: list => list[whole(0, list.length - 1)], sure: chance => next() < chance, many: (from, to, make) => Array.from({ length: whole(from, to) }, (_, at) => make(at)) };
};

export const rounds = (count, check) => {
  for (let seed = 1; seed <= count; seed++) {
    try { check(random(seed)); } catch (error) { throw new Error(`seed ${seed}: ${error.message}`, { cause: error }); }
  }
};

export const screen = () => {
  const values = new Map(), calls = [];
  return { values, calls, set: (name, value) => values.set(name, value), value: name => values.get(name), call: (...parts) => calls.push(parts), top: () => {}, focus: () => {} };
};

export class Grid {
  canvas = { width: 0, height: 0 };
  open = [];
  spent = 0;

  constructor() { this.reset(); }
  reset() { Object.assign(this, { cells: new Map(), clips: [], open: [], factor: 1, shift: [0, 0], path: [] }); }
  setTransform(by, b, c, d, x = 0, y = 0) { [this.factor, this.shift] = [by, [x, y]]; }
  translate(x, y) { this.shift = [this.shift[0] + x * this.factor, this.shift[1] + y * this.factor]; }
  placed(box) { return box.map((side, at) => side * this.factor + this.shift[at % 2]); }
  save() { this.open.push([this.clips, this.factor, this.shift]); }
  restore() { [this.clips, this.factor, this.shift] = this.open.pop(); }
  beginPath() { this.path = []; }
  rect(x, y, w, h) { this.path.push(this.placed([x, y, x + w, y + h])); }
  clip() { this.clips = [...this.clips, this.path]; }

  each(box, act) {
    const [left, top, right, bottom] = this.placed(box), { width, height } = this.canvas;
    for (let y = Math.max(0, Math.floor(top)); y < Math.min(height, bottom); y++) {
      for (let x = Math.max(0, Math.floor(left)); x < Math.min(width, right); x++) {
        const inside = ([l, t, r, b]) => x + 0.5 >= l && x + 0.5 < r && y + 0.5 >= t && y + 0.5 < b;
        if (inside([left, top, right, bottom]) && this.clips.every(path => path.some(inside))) act(y * width + x);
      }
    }
  }

  clearRect(x, y, w, h) { this.each([x, y, x + w, y + h], cell => this.cells.delete(cell)); }
  ink(box, color) {
    this.each(box, cell => {
      this.spent++;
      this.cells.set(cell, Math.imul((this.cells.get(cell) ?? 7) ^ color, 16777619) >>> 0);
    });
  }

  drawImage({ grid }, x, y, w, h) {
    const [left, top] = this.placed([x, y]).map(Math.round), { width } = grid.canvas;
    this.each([x, y, x + w, y + h], cell => {
      const from = grid.cells.get((Math.floor(cell / this.canvas.width) - top) * width + cell % this.canvas.width - left);
      if (from !== undefined) this.cells.set(cell, from);
    });
  }
}
