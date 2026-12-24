import { whole } from './area.mjs';
import { paint } from './text.mjs';

const far = 1e4;
export const kinds = { quad: 0, shadow: 1, inset: 2, fill: 3, stroke: 4, text: 5, image: 6, wall: 7, glass: 8, layer: 9, mask: 10, blend: 11, row: 12, strip: 13 };

const inks = new Map();
const ink = color => {
  let made = inks.get(color);
  if (!made) {
    if (inks.size > 512) inks.clear();
    inks.set(color, made = paint(color));
  }
  return made;
};

const blend = (context, color, data, at, x, y, w, h) => {
  const count = data[at];
  if (!count) return ink(color);
  const turn = data[at + 1] * Math.PI / 180, dx = Math.sin(turn), dy = -Math.cos(turn), reach = (Math.abs(w * dx) + Math.abs(h * dy)) / 2, [cx, cy] = [x + w / 2, y + h / 2];
  const made = context.createLinearGradient(cx - dx * reach, cy - dy * reach, cx + dx * reach, cy + dy * reach);
  for (let stop = 0; stop < count; stop++) made.addColorStop(Math.min(1, Math.max(0, data[at + 2 + stop * 2])), ink(data[at + 3 + stop * 2]));
  return made;
};
const after = (data, at) => at + (data[at] ? 2 + data[at] * 2 : 1);

const shape = (context, x, y, w, h, radii) => {
  context.beginPath();
  if (radii.some(radius => radius > 0)) context.roundRect(x, y, w, h, radii); else context.rect(x, y, w, h);
};

const shades = new Map();
const shaded = (key, width, height, scale, draw) => {
  let made = shades.get(key);
  if (made) return made;
  if (shades.size > 96) shades.clear();
  made = new OffscreenCanvas(Math.ceil(width * scale), Math.ceil(height * scale));
  const context = made.getContext('2d');
  context.scale(scale, scale);
  draw(context);
  shades.set(key, made);
  return made;
};
const cast = (context, scale, color, blur, dx, dy) => Object.assign(context, { shadowColor: ink(color), shadowBlur: blur * scale, shadowOffsetX: (dx + far) * scale, shadowOffsetY: dy * scale });

const outside = (context, scale, [x, y, w, h, radius, blur, color]) => {
  if (!(w > 0 && h > 0)) return;
  const edge = Math.ceil(blur * 1.5) + 1, made = shaded([w, h, radius, blur, color, scale].join(), w + edge * 2, h + edge * 2, scale, own => {
    cast(own, scale, color, blur, 0, 0);
    own.beginPath();
    own.roundRect(edge - far, edge, w, h, radius);
    own.fill();
  });
  context.drawImage(made, x - edge, y - edge, made.width / scale, made.height / scale);
};

const inside = (context, scale, [x, y, w, h, radius, dx, dy, blur, spread, color]) => {
  if (!(w > 0 && h > 0)) return;
  const made = shaded(['in', w, h, radius, dx, dy, blur, spread, color, scale].join(), w, h, scale, own => {
    shape(own, 0, 0, w, h, [radius]);
    own.clip();
    cast(own, scale, color, blur, dx, dy);
    own.beginPath();
    own.rect(-far - w, -h - blur * 2, w * 3, h * 3 + blur * 4);
    own.roundRect(spread - far, spread, Math.max(0, w - spread * 2), Math.max(0, h - spread * 2), Math.max(0, radius - spread));
    own.fill('evenodd');
  });
  context.drawImage(made, x, y, made.width / scale, made.height / scale);
};

const trace = (data, at, end, x, y) => {
  const path = new Path2D();
  while (at < end) {
    const verb = data[at];
    if (verb === 0) path.moveTo(data[at + 1] + x, data[at + 2] + y);
    else if (verb === 1) path.lineTo(data[at + 1] + x, data[at + 2] + y);
    else if (verb === 2) path.bezierCurveTo(data[at + 1] + x, data[at + 2] + y, data[at + 3] + x, data[at + 4] + y, data[at + 5] + x, data[at + 6] + y);
    else path.closePath();
    at += [3, 3, 7, 1][verb];
  }
  return path;
};

export const tools = ({ type, images, wall }) => [
  (context, data, at) => {
    const [x, y, w, h, tl, tr, br, bl, color, border, edge] = data.subarray(at, at + 11), radii = [tl, tr, br, bl];
    if (data[at + 11] || color & 255) {
      context.fillStyle = blend(context, color, data, at + 11, x, y, w, h);
      shape(context, x, y, w, h, radii);
      context.fill();
    }
    if (!(border > 0) || !(edge & 255)) return;
    context.fillStyle = ink(edge);
    shape(context, x, y, w, h, radii);
    if (w > border * 2 && h > border * 2) context.roundRect(x + border, y + border, w - border * 2, h - border * 2, radii.map(radius => Math.max(0, radius - border)));
    context.fill('evenodd');
  },
  (context, data, at, end, thing, scale) => outside(context, scale, data.subarray(at, end)),
  (context, data, at, end, thing, scale) => inside(context, scale, data.subarray(at, end)),
  (context, data, at, end) => {
    const [x, y, w, h, color, odd] = data.subarray(at, at + 6);
    context.fillStyle = blend(context, color, data, at + 6, x, y, w, h);
    context.fill(trace(data, after(data, at + 6), end, x, y), odd ? 'evenodd' : 'nonzero');
  },
  (context, data, at, end) => {
    const [x, y, w, h, color, width, cap, join, count] = data.subarray(at, at + 9), next = at + 9 + count;
    context.strokeStyle = blend(context, color, data, next, x, y, w, h);
    context.lineWidth = width;
    context.lineCap = ['butt', 'round', 'square'][cap] ?? 'butt';
    context.lineJoin = ['miter', 'round', 'bevel'][join] ?? 'miter';
    context.setLineDash([...data.subarray(at + 9, next)]);
    context.stroke(trace(data, after(data, next), end, x, y));
    context.setLineDash([]);
  },
  (context, data, at, end, block, scale, down) => type.draw(context, block, data[at], data[at + 1], whole((data[at + 2] + down) * scale) / scale - down, data[at + 3], data[at + 4], data[at + 5] ? ink(data[at + 6]) : null),
  (context, data, at, end, item) => {
    const [time, x, y, w, h, ix, iy, iw, ih, tl, tr, br, bl, tint, opacity] = data.subarray(at, at + 15);
    images.draw(context, item, time, [x, y, w, h], [ix, iy, iw, ih], [tl, tr, br, bl], tint & 255 ? ink(tint) : null, opacity);
  },
  (context, data, at) => context.drawImage(wall.made.canvas, data[at + 1], data[at + 2], data[at + 3], data[at + 4]),
  (context, data, at, end, { made, x, y, room: [left, top, right, bottom] }, scale) => {
    const [width, height] = [right - left, bottom - top];
    if (!made) return;
    context.save();
    context.beginPath();
    context.rect(left / scale, top / scale, width / scale, height / scale);
    context.clip();
    context.globalCompositeOperation = 'copy';
    context.drawImage(made, x, y, width, height, left / scale, top / scale, width / scale, height / scale);
    context.restore();
  },
];
