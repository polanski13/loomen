import { Lottie } from './lottie.mjs';
import { picture, surely } from './surely.mjs';

const most = 48, moving = /\.(mp4|webm|mov)$/i, still = /\.(png|jpe?g|webp|gif|avif|svg)$/i;

export class Images {
  items = [null];

  constructor(base, changed) { [this.base, this.changed] = [base, changed]; }

  open(path) {
    const item = { state: 0, width: 0, height: 0, duration: 0, source: null, tinted: new Map(), fitted: new Map() };
    const done = state => { item.state = state; this.changed(); };
    if (still.test(path)) {
      const image = new Image();
      picture(image, this.base + path).then(() => {
        Object.assign(item, { source: image, width: image.naturalWidth, height: image.naturalHeight });
        done(1);
      }, () => done(2));
    } else if (moving.test(path)) {
      const video = Object.assign(document.createElement('video'), { muted: true, loop: true, playsInline: true, src: this.base + path });
      video.addEventListener('loadeddata', () => {
        Object.assign(item, { source: video, width: video.videoWidth, height: video.videoHeight, moving: true });
        const next = () => {
          if (item.shown) this.changed();
          item.shown = false;
          video.requestVideoFrameCallback(next);
        };
        if (video.requestVideoFrameCallback) next();
        video.play().catch(() => {});
        done(1);
      }, { once: true });
      video.addEventListener('error', () => done(2), { once: true });
    } else if (path.endsWith('.tgs')) {
      surely(async () => Lottie.load(await (await fetch(this.base + path)).arrayBuffer()), 3).then(lottie => {
        Object.assign(item, { lottie, width: lottie.width, height: lottie.height, duration: lottie.duration });
        done(1);
      }).catch(() => done(2));
    } else {
      queueMicrotask(() => done(2));
    }
    return this.items.push(item) - 1;
  }

  moment(item, time) {
    if (!item.lottie) return item.moving ? item.source.currentTime : 0;
    const rate = item.lottie.data.fr;
    return Math.floor(time % item.duration * rate + 1e-4) / rate;
  }

  frame(item, at, width, height) {
    if (!item.lottie) return item.source;
    const wide = Math.max(1, Math.ceil(width)), tall = Math.max(1, Math.ceil(height));
    const key = `${wide}:${tall}`, sizes = item.sizes ??= new Map();
    let kept = sizes.get(key);
    if (kept?.at === at) return kept.source;
    if (!kept) {
      if (sizes.size === 4) sizes.delete(sizes.keys().next().value);
      sizes.set(key, kept = { source: new OffscreenCanvas(wide, tall) });
    }
    const context = kept.source.getContext('2d');
    context.reset();
    context.scale(wide / item.width, tall / item.height);
    item.lottie.draw(context, at);
    kept.at = at;
    return kept.source;
  }

  tint(item, source, color, at) {
    const { width, height } = item.lottie ? source : item, key = `${color}/${width}/${height}`, known = item.tinted.get(key);
    if (known && !item.moving && known.at === at) return known.canvas;
    const { trial } = item;
    if (trial?.key === key && trial.at === at && !item.moving) {
      if (item.tinted.size >= most) item.tinted.delete(item.tinted.keys().next().value);
      item.tinted.set(key, trial);
      item.trial = null;
      return trial.canvas;
    }
    const canvas = known?.canvas ?? (trial?.canvas.width === width && trial.canvas.height === height ? trial.canvas : new OffscreenCanvas(width, height)), context = canvas.getContext('2d');
    context.reset();
    context.drawImage(source, 0, 0);
    context.globalCompositeOperation = 'source-in';
    context.fillStyle = color;
    context.fillRect(0, 0, width, height);
    if (known) known.at = at; else item.trial = { key, canvas, at };
    return canvas;
  }

  fitted(item, source, width, height, radii, crop, tint, at) {
    const key = [width, height, radii, crop.map(side => Math.round(side * 16)), tint].join();
    const known = item.fitted.get(key);
    if (known) return known;
    if (item.fitted.size >= most) item.fitted.delete(item.fitted.keys().next().value);
    const made = new OffscreenCanvas(width, height), context = made.getContext('2d');
    context.imageSmoothingQuality = 'high';
    if (radii.some(radius => radius > 0)) {
      context.beginPath();
      context.roundRect(0, 0, width, height, radii);
      context.clip();
    }
    context.drawImage(tint ? this.tint(item, source, tint, at) : source, ...crop, 0, 0, width, height);
    item.fitted.set(key, made);
    return made;
  }

  draw(context, item, at, [x, y, w, h], [ix, iy, iw, ih], radii, tint, opacity) {
    const ratio = context.getTransform().a, source = this.frame(item, at, iw * ratio, ih * ratio);
    const kx = (item.lottie ? source.width : item.width) / iw, ky = (item.lottie ? source.height : item.height) / ih;
    const left = Math.max(x, ix), top = Math.max(y, iy), right = Math.min(x + w, ix + iw), bottom = Math.min(y + h, iy + ih);
    if (right <= left || bottom <= top) return;
    const crop = [(left - ix) * kx, (top - iy) * ky, (right - left) * kx, (bottom - top) * ky], round = radii.some(radius => radius > 0);
    const wide = Math.round((right - left) * ratio), tall = Math.round((bottom - top) * ratio), alpha = context.globalAlpha;
    context.globalAlpha = alpha * opacity;
    const still = !item.duration && !item.moving && wide > 0 && tall > 0, place = [Math.round(left * ratio) / ratio, Math.round(top * ratio) / ratio, wide / ratio, tall / ratio];
    if (still && !round && crop[2] < wide + 0.5 && crop[3] < tall + 0.5) {
      context.drawImage(tint ? this.tint(item, source, tint, at) : source, ...crop, ...place);
    } else if (still && wide * tall < 4e6) {
      context.drawImage(this.fitted(item, source, wide, tall, radii.map(radius => radius * ratio), crop, tint, at), ...place);
    } else if (round) {
      context.save();
      context.beginPath();
      context.roundRect(x, y, w, h, radii);
      context.clip();
      context.drawImage(tint ? this.tint(item, source, tint, at) : source, ...crop, left, top, right - left, bottom - top);
      context.restore();
    } else {
      context.drawImage(tint ? this.tint(item, source, tint, at) : source, ...crop, left, top, right - left, bottom - top);
    }
    context.globalAlpha = alpha;
  }
}
