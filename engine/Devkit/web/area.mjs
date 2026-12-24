const apart = 8, most = 6;
export const whole = value => Math.floor(value + 0.5 + 1 / 64);
export const meets = (a, b, gap = 0) => a[0] < b[2] + gap && b[0] < a[2] + gap && a[1] < b[3] + gap && b[1] < a[3] + gap;
export const both = (a, b) => [Math.min(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[2], b[2]), Math.max(a[3], b[3])];
const size = ([left, top, right, bottom]) => (right - left) * (bottom - top);

export const arranged = sizes => {
  const places = [], width = Math.max(...sizes.map(([width]) => width));
  let x = 0, y = 0, tall = 0;
  for (const [order, [wide, high]] of [...sizes.entries()].sort(([, a], [, b]) => b[1] - a[1] || b[0] - a[0])) {
    if (x + wide > width) [x, y, tall] = [0, y + tall, 0];
    places[order] = [x, y];
    [x, tall] = [x + wide, Math.max(tall, high)];
  }
  return { places, size: [width, y + tall] };
};

export class Area {
  boxes = [];

  constructor(width, height, scale) { [this.width, this.height, this.scale] = [width, height, scale]; }

  add(left, top, right, bottom) {
    const { width, height, scale, boxes } = this;
    let box = [Math.max(0, Math.floor(left * scale - 1) / scale), Math.max(0, Math.floor(top * scale - 1) / scale), Math.min(width, Math.ceil(right * scale + 1) / scale), Math.min(height, Math.ceil(bottom * scale + 1) / scale)];
    if (this.full || !(box[2] > box[0] && box[3] > box[1])) return;
    for (let at = 0; at < boxes.length;) {
      if (!meets(boxes[at], box, apart)) {
        at++;
        continue;
      }
      box = both(boxes[at], box);
      boxes.splice(at, 1);
      at = 0;
    }
    boxes.push(box);
    if (boxes.length > most) this.boxes = [boxes.reduce(both)];
  }

  none() { this.boxes = []; }

  all() { this.boxes = [[0, 0, this.width, this.height]]; }

  meets(box) { return this.boxes.some(own => meets(own, box)); }

  get empty() { return !this.boxes.length; }

  get full() { return size([0, 0, this.width, this.height]) * 0.7 <= this.boxes.reduce((sum, box) => sum + size(box), 0); }
}
