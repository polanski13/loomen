const matrix = (a, b, c, d, e, f) => new DOMMatrix([a, b, c, d, e, f]);

const curve = (t, x1, y1, x2, y2) => {
  const at = (s, a, b) => 3 * (1 - s) ** 2 * s * a + 3 * (1 - s) * s * s * b + s ** 3;
  let low = 0, high = 1;
  for (let step = 0; step < 24; step++) {
    const middle = (low + high) / 2;
    if (at(middle, x1, x2) < t) low = middle; else high = middle;
  }
  return at((low + high) / 2, y1, y2);
};

const pick = (value, index) => Array.isArray(value) ? value[Math.min(index, value.length - 1)] : value;

const mix = (from, to, amount) => {
  if (typeof from === 'number') return from + (to - from) * (typeof amount === 'function' ? amount(0) : amount);
  if (Array.isArray(from)) return from.map((part, index) => mix(part, to[index] ?? part, typeof amount === 'function' ? amount(index) : amount));
  const even = typeof amount === 'function' ? amount(0) : amount;
  return { c: from.c, v: mix(from.v, to.v, even), i: mix(from.i, to.i, even), o: mix(from.o, to.o, even) };
};

const bezier = (a, b, c, d, t) => (1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d;

const plain = value => Array.isArray(value) && value.length === 1 && typeof value[0] === 'object' ? value[0] : value;

const read = (property, frame, fallback) => {
  if (property === undefined) return fallback;
  const keys = property.k;
  if (!Array.isArray(keys) || typeof keys[0] !== 'object' || keys[0].t === undefined) return plain(keys);
  if (frame <= keys[0].t) return plain(keys[0].s);
  const at = keys.findLastIndex(key => key.t <= frame), key = keys[at], next = keys[at + 1];
  if (!next) return plain(key.s ?? keys[at - 1].e ?? keys[at - 1].s);
  const from = plain(key.s), to = plain(key.e ?? next.s);
  if (key.h === 1 || to === undefined) return from;
  const part = (frame - key.t) / (next.t - key.t);
  const eased = index => key.o && key.i ? curve(part, pick(key.o.x, index), pick(key.o.y, index), pick(key.i.x, index), pick(key.i.y, index)) : part;
  if (key.to && key.ti && [...key.to, ...key.ti].some(Boolean)) {
    const amount = eased(0);
    return from.map((value, index) => bezier(value, value + (key.to[index] ?? 0), to[index] + (key.ti[index] ?? 0), to[index], amount));
  }
  return mix(from, to, eased);
};

const number = (property, frame, fallback) => {
  const value = read(property, frame, fallback);
  return Array.isArray(value) ? value[0] : value;
};

const placement = (transform, frame) => {
  const split = transform.p?.s, position = split ? [number(transform.p.x, frame, 0), number(transform.p.y, frame, 0)] : read(transform.p, frame, [0, 0]);
  const [ax, ay] = read(transform.a, frame, [0, 0]), [sx, sy] = read(transform.s, frame, [100, 100]), skew = number(transform.sk, frame, 0);
  const made = matrix(1, 0, 0, 1, position[0], position[1]).rotateSelf(number(transform.r ?? transform.rz, frame, 0));
  if (skew) {
    const axis = number(transform.sa, frame, 0);
    made.rotateSelf(axis).multiplySelf(matrix(1, 0, Math.tan(-skew * Math.PI / 180), 1, 0, 0)).rotateSelf(-axis);
  }
  return made.scaleSelf(sx / 100, sy / 100).translateSelf(-ax, -ay);
};

const outline = shape => {
  const path = new Path2D(), { v, i, o, c } = shape;
  if (!v?.length) return path;
  path.moveTo(v[0][0], v[0][1]);
  for (let at = 1; at < v.length + (c ? 1 : 0); at++) {
    const from = at - 1, to = at % v.length;
    path.bezierCurveTo(v[from][0] + o[from][0], v[from][1] + o[from][1], v[to][0] + i[to][0], v[to][1] + i[to][1], v[to][0], v[to][1]);
  }
  if (c) path.closePath();
  return path;
};

const length = shape => {
  const { v, i, o, c } = shape;
  let total = 0;
  for (let at = 1; at < v.length + (c ? 1 : 0); at++) {
    const a = v[at - 1], b = v[at % v.length], x = [a[0], a[0] + o[at - 1][0], b[0] + i[at % v.length][0], b[0]], y = [a[1], a[1] + o[at - 1][1], b[1] + i[at % v.length][1], b[1]];
    let [px, py] = a;
    for (let step = 1; step <= 24; step++) {
      const nx = bezier(...x, step / 24), ny = bezier(...y, step / 24);
      total += Math.hypot(nx - px, ny - py);
      [px, py] = [nx, ny];
    }
  }
  return total;
};

const colour = (value, opacity) => `rgba(${value.slice(0, 3).map(part => Math.round(part * 255)).join()},${opacity})`;

export class Lottie {
  constructor(data) {
    Object.assign(this, { data, width: data.w, height: data.h, duration: (data.op - data.ip) / data.fr });
    this.assets = Object.fromEntries((data.assets ?? []).map(asset => [asset.id, asset]));
  }

  static async load(bytes) {
    const packed = new Uint8Array(bytes), gzip = packed[0] === 0x1f && packed[1] === 0x8b;
    const body = gzip ? new Response(new Blob([packed]).stream().pipeThrough(new DecompressionStream('gzip'))) : new Response(packed);
    return new Lottie(await body.json());
  }

  draw(context, time) {
    const { ip, op, fr, layers } = this.data;
    this.layers(context, layers, ip + Math.min(time * fr, op - ip - 0.001));
  }

  layers(context, layers, frame) {
    const byIndex = new Map(layers.map(layer => [layer.ind, layer]));
    const chain = layer => {
      const own = placement(layer.ks, frame), parent = byIndex.get(layer.parent);
      return parent && parent !== layer ? chain(parent).multiplySelf(own) : own;
    };
    for (let at = layers.length - 1; at >= 0; at--) {
      const layer = layers[at], matte = layer.tt ? layers[at - 1] : null;
      if (layer.td || layer.hd || frame < layer.ip || frame >= layer.op) continue;
      const opacity = number(layer.ks.o, frame, 100) / 100, masks = (layer.masksProperties ?? []).filter(mask => mask.mode !== 'n');
      if (opacity <= 0 || layer.ty === 3) continue;
      const place = chain(layer);
      if (!matte && !masks.length && (opacity === 1 || layer.ty === 4)) {
        this.layer(context, layer, frame, place, opacity);
        continue;
      }
      const sheet = this.sheet(context), own = sheet.getContext('2d');
      this.layer(own, layer, frame, place, 1);
      for (const mask of masks) this.mask(own, mask, frame, place);
      if (matte) {
        const cover = this.sheet(context);
        this.layer(cover.getContext('2d'), matte, frame, chain(matte), number(matte.ks.o, frame, 100) / 100);
        this.stamp(own, cover, layer.tt === 2 ? 'destination-out' : 'destination-in', 1);
      }
      this.stamp(context, sheet, 'source-over', opacity);
    }
  }

  sheet(context) {
    const made = new OffscreenCanvas(context.canvas.width, context.canvas.height);
    made.getContext('2d').setTransform(context.getTransform());
    return made;
  }

  stamp(context, sheet, mode, opacity) {
    context.save();
    context.resetTransform();
    context.globalCompositeOperation = mode;
    context.globalAlpha *= opacity;
    context.drawImage(sheet, 0, 0);
    context.restore();
  }

  mask(context, mask, frame, place) {
    const cover = this.sheet(context), own = cover.getContext('2d'), path = outline(read(mask.pt, frame));
    own.transform(place.a, place.b, place.c, place.d, place.e, place.f);
    own.globalAlpha = number(mask.o, frame, 100) / 100;
    own.fill(path);
    this.stamp(context, cover, (mask.mode === 's') !== Boolean(mask.inv) ? 'destination-out' : 'destination-in', 1);
  }

  layer(context, layer, frame, place, opacity) {
    context.save();
    context.transform(place.a, place.b, place.c, place.d, place.e, place.f);
    context.globalAlpha *= opacity;
    if (layer.ty === 4) this.shapes(context, layer.shapes, frame);
    if (layer.ty === 1) {
      context.fillStyle = layer.sc;
      context.fillRect(0, 0, layer.sw, layer.sh);
    }
    if (layer.ty === 0 && this.assets[layer.refId]) {
      context.beginPath();
      context.rect(0, 0, layer.w, layer.h);
      context.clip();
      const remapped = layer.tm ? number(layer.tm, frame) * this.data.fr : (frame - layer.st) / (layer.sr || 1);
      this.layers(context, this.assets[layer.refId].layers, remapped);
    }
    context.restore();
  }

  shapes(context, items, frame) {
    const own = [], paints = [], trims = items.filter(item => item.ty === 'tm' && !item.hd);
    for (const item of items) {
      if (item.hd) continue;
      if (item.ty === 'gr') {
        const transform = item.it.find(part => part.ty === 'tr'), moved = transform ? placement(transform, frame) : new DOMMatrix();
        const opacity = transform ? number(transform.o, frame, 100) / 100 : 1;
        paints.push(() => {
          context.save();
          context.globalAlpha *= opacity;
          context.transform(moved.a, moved.b, moved.c, moved.d, moved.e, moved.f);
          this.shapes(context, item.it, frame);
          context.restore();
        });
        this.gather(item.it, frame, moved, own);
      } else if (['fl', 'gf', 'st', 'gs'].includes(item.ty)) {
        const reach = own.length;
        paints.push(() => this.paint(context, item, own.slice(0, reach), frame, trims));
      } else {
        this.gather([item], frame, new DOMMatrix(), own);
      }
    }
    for (const act of paints.reverse()) act();
  }

  gather(items, frame, place, into) {
    for (const item of items) {
      if (item.hd) continue;
      let path = null, size = 0;
      if (item.ty === 'sh') {
        const shape = read(item.ks, frame);
        [path, size] = [outline(shape), () => length(shape)];
      } else if (item.ty === 'el' || item.ty === 'rc') {
        const [x, y] = read(item.p, frame, [0, 0]), [w, h] = read(item.s, frame, [0, 0]).map(Math.abs);
        path = new Path2D();
        if (item.ty === 'el') path.ellipse(x, y, w / 2, h / 2, -Math.PI / 2, 0, Math.PI * 2);
        else path.roundRect(x - w / 2, y - h / 2, w, h, Math.min(number(item.r, frame, 0), w / 2, h / 2));
        size = () => item.ty === 'el' ? Math.PI * (w + h) / 2 : 2 * (w + h);
      } else if (item.ty === 'gr') {
        const transform = item.it.find(part => part.ty === 'tr');
        this.gather(item.it, frame, transform ? place.multiply(placement(transform, frame)) : place, into);
      }
      if (path) into.push({ path, size, place });
    }
  }

  paint(context, item, outlines, frame, trims) {
    const whole = new Path2D(), opacity = number(item.o, frame, 100) / 100, stroke = item.ty === 'st' || item.ty === 'gs';
    for (const { path, place } of outlines) whole.addPath(path, place);
    const ink = item.g ? this.gradient(context, item, frame, opacity) : colour(read(item.c, frame, [0, 0, 0]), opacity);
    if (!stroke) {
      context.fillStyle = ink;
      context.fill(whole, item.r === 2 ? 'evenodd' : 'nonzero');
      return;
    }
    context.strokeStyle = ink;
    context.lineWidth = number(item.w, frame, 1);
    context.lineCap = ['butt', 'round', 'square'][item.lc - 1] ?? 'butt';
    context.lineJoin = ['miter', 'round', 'bevel'][item.lj - 1] ?? 'miter';
    context.miterLimit = item.ml ?? 4;
    const dashes = (item.d ?? []).filter(part => part.n !== 'o').map(part => number(part.v, frame, 0));
    if (!trims.length) {
      context.setLineDash(dashes);
      context.stroke(whole);
      context.setLineDash([]);
      return;
    }
    const [trim] = trims, turn = number(trim.o, frame, 0) / 360, [a, b] = [number(trim.s, frame, 0) / 100, number(trim.e, frame, 100) / 100];
    const [from, to] = [Math.min(a, b), Math.max(a, b)];
    if (to - from <= 0) return;
    for (const { path, place, size } of outlines) {
      const total = size(), part = new Path2D();
      part.addPath(path, place);
      context.setLineDash(to - from >= 1 ? [] : [(to - from) * total, (1 - to + from) * total]);
      context.lineDashOffset = -((from + turn) % 1 + 1) % 1 * total;
      context.stroke(part);
    }
    context.setLineDash([]);
    context.lineDashOffset = 0;
  }

  gradient(context, item, frame, opacity) {
    const [x1, y1] = read(item.s, frame), [x2, y2] = read(item.e, frame), values = read(item.g.k, frame), count = item.g.p;
    const made = item.t === 2 ? context.createRadialGradient(x1, y1, 0, x1, y1, Math.hypot(x2 - x1, y2 - y1)) : context.createLinearGradient(x1, y1, x2, y2);
    const clear = at => {
      let alpha = values[count * 4 + 1] ?? 1;
      for (let stop = count * 4; stop + 1 < values.length; stop += 2) if (values[stop] <= at) alpha = values[stop + 1];
      return alpha;
    };
    for (let stop = 0; stop < count; stop++) {
      const at = values[stop * 4];
      made.addColorStop(Math.min(1, Math.max(0, at)), colour(values.slice(stop * 4 + 1, stop * 4 + 4), opacity * clear(at)));
    }
    return made;
  }
}
