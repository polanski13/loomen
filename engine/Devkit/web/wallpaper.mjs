import { picture } from './surely.mjs';

const spots = [[0.80, 0.10], [0.60, 0.20], [0.35, 0.25], [0.25, 0.60], [0.20, 0.90], [0.40, 0.80], [0.65, 0.75], [0.75, 0.40]];
const side = 16, tallest = 500, turning = 500;

export const ease = (part, [ax, ay, bx, by] = [0.23, 1, 0.32, 1]) => {
  const at = (a, b, t) => ((1 - 3 * b + 3 * a) * t + 3 * b - 6 * a) * t * t + 3 * a * t;
  let [low, high] = [0, 1];
  for (let step = 0; step < 20; step++) {
    const middle = (low + high) / 2;
    if (at(ax, bx, middle) < part) low = middle; else high = middle;
  }
  return at(ay, by, (low + high) / 2);
};

const places = phase => {
  const from = Math.floor(phase), part = phase - from, at = shift => [0, 1, 2, 3].map(index => spots[(index * 2 + shift) % spots.length]);
  const [now, next] = [at(from), at(from + 1)];
  return now.map(([x, y], index) => [x + (next[index][0] - x) * part, 1 - (y + (next[index][1] - y) * part)]);
};

export const grain = (width, height) => {
  const tall = width > side ? Math.ceil(height * side / width) : height, wide = Math.min(side, width);
  return tall > side ? [Math.ceil(wide * side / tall), side] : [wide, tall];
};

export const blend = (colors, width, height, phase) => {
  const pixels = new Uint8ClampedArray(width * height * 4), points = places(phase);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const dx = x / width - 0.5, dy = y / height - 0.5, turn = 0.35 * Math.hypot(dx, dy), angle = turn * turn * 0.8 * 8;
      const [sin, cos] = [Math.sin(angle), Math.cos(angle)];
      const px = Math.min(1, Math.max(0, 0.5 + dx * cos - dy * sin)), py = Math.min(1, Math.max(0, 0.5 + dx * sin + dy * cos));
      let total = 0;
      const sum = [0, 0, 0];
      colors.forEach((color, index) => {
        const [cx, cy] = points[index % points.length], weight = Math.max(0, 0.92 - Math.hypot(px - cx, py - cy)) ** 3;
        total += weight;
        for (let part = 0; part < 3; part++) sum[part] += (color >>> 24 - part * 8 & 255) * weight;
      });
      const at = (y * width + x) * 4;
      for (let part = 0; part < 3; part++) pixels[at + part] = Math.trunc(sum[part] / (total || 1));
      pixels[at + 3] = 255;
    }
  }
  return pixels;
};

export class Wallpaper {
  constructor(base, changed) {
    Object.assign(this, { base, changed, patterns: new Map(), key: '', version: 0, small: new OffscreenCanvas(side, side).getContext('2d'), made: new OffscreenCanvas(1, 1).getContext('2d') });
  }

  pattern(name) {
    if (!name) return null;
    if (!this.patterns.has(name)) {
      const image = Object.assign(new Image(), { decoding: 'async' });
      this.patterns.set(name, image);
      picture(image, this.base + name).then(() => { image.ready = true; this.changed(); }, () => console.error(`${name} did not load`));
    }
    const image = this.patterns.get(name);
    return image.ready ? image : null;
  }

  ready(scale, look, w, h, phase) {
    const [colors, name, intensity, dark] = look.split('\n'), [width, height] = [w, h].map(value => Math.ceil(value * scale)), image = this.pattern(name);
    const key = [look, width, height, Boolean(image)].join(), now = performance.now(), fresh = key !== this.key;
    if (fresh) {
      Object.assign(this, { key, width, height, tile: this.cover(width, height, image, Number(intensity) / 100, Boolean(dark), scale), turn: null, grain: grain(width / scale, height / scale) });
      this.colors = colors.split(',').map(Number);
      this.mix = dark ? ['source-over', 1] : ['soft-light', Number(intensity) / 100];
    } else if (phase !== this.phase) this.turn = { from: this.shown, start: now };
    this.phase = phase;
    const part = this.turn ? Math.min(1, (now - this.turn.start) / turning) : 1, moving = part < 1;
    if (moving) this.changed();
    if (fresh || part === 1 && this.shown !== phase || moving && now - this.painted > 30) {
      this.shown = moving ? this.turn.from + (phase - this.turn.from) * ease(part) : phase;
      this.painted = now;
      this.paint();
    }
    if (!moving) this.turn = null;
    return [this.version, width / scale, height / scale];
  }

  paint() {
    this.version++;
    const { small, made, tile, width, height, grain: [low, high] } = this;
    [small.canvas.width, small.canvas.height] = [low, high];
    small.putImageData(new ImageData(blend(this.colors, low, high, this.shown), low, high), 0, 0);
    if (made.canvas.width === width && made.canvas.height === height) made.reset();
    else [made.canvas.width, made.canvas.height] = [width, height];
    made.imageSmoothingQuality = 'high';
    made.drawImage(small.canvas, 0, 0, low, high, 0, 0, width, height);
    if (!tile) return;
    [made.globalCompositeOperation, made.globalAlpha] = this.mix;
    made.drawImage(tile, 0, 0);
  }

  cover(width, height, image, strength, dark, scale) {
    if (!image && !dark) return null;
    const tile = new OffscreenCanvas(width, height).getContext('2d');
    if (dark) {
      tile.fillStyle = '#000';
      tile.fillRect(0, 0, width, height);
    }
    if (!image) return tile.canvas;
    const tall = Math.max(tallest * scale, height), wide = tall * image.naturalWidth / image.naturalHeight;
    if (dark) [tile.globalCompositeOperation, tile.globalAlpha] = ['destination-out', strength];
    for (let left = 0; left < width; left += wide) tile.drawImage(image, left, 0, wide, tall);
    return tile.canvas;
  }
}
