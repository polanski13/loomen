import { whole } from './area.mjs';
import { Glass } from './glass.mjs';
import { Images } from './images.mjs';
import { kinds, tools } from './ops.mjs';
import { Sheet } from './sheet.mjs';
import { Strip } from './tiles.mjs';
import { Typesetter } from './text.mjs';
import { Wallpaper } from './wallpaper.mjs';
import { read } from './voice.mjs';

const none = [Infinity, Infinity, -Infinity, -Infinity], everywhere = [-1e7, -1e7, 1e7, 1e7], steps = [3, 3, 7, 1], [quad, shadow, inset, fill, stroke, writing, picture, wall] = Object.values(kinds);
const reach = (box, x, y) => [Math.min(box[0], x), Math.min(box[1], y), Math.max(box[2], x), Math.max(box[3], y)];

export const canvasImports = (canvas, { memory, base, redraw, wake, field, copy, open, event, input, under, watched = 0, voice = () => null }) => {
  const decoder = new TextDecoder(), type = new Typesetter(new OffscreenCanvas(1, 1).getContext('2d')), images = new Images(base, redraw), paper = new Wallpaper(base, redraw);
  const draws = tools({ type, images, wall: paper }), sheet = new Sheet(canvas.getContext('2d'), draws), glass = new Glass(sheet, redraw, under);
  let layers = [], scale = 1, size = [0, 0], clips = [], clip = none, outline = [], dash = [], box = none, gradient = null;
  const string = at => {
    const bytes = new Uint8Array(memory().buffer);
    return decoder.decode(bytes.subarray(at, bytes.indexOf(0, at)));
  };
  const stops = () => {
    const made = gradient?.length > 2 ? gradient : [0];
    gradient = null;
    return made;
  };
  const snap = value => whole(value * scale) / scale;
  const edges = (at, size) => {
    const from = snap(at);
    return [from, size > 0 ? Math.max(1 / scale, snap(at + size) - from) : 0];
  };
  const rows = new Map(), drawn = () => {
    const made = outline.slice();
    for (let at = 0; at < made.length; at += steps[made[at]]) for (let side = 1; side < steps[made[at]]; side++) made[at + side] -= box[side % 2 ? 0 : 1];
    return made;
  };
  const strips = new Map(), faults = () => (glass.missed ? 2 : 0) | (unsettled ? 1 : 0);
  let last = 0, laid = 0, unsettled = false, fault = 0;
  const asked = id => {
    const item = images.items[id];
    if (item?.state === 0) unsettled = true;
    return item;
  };
  const line = (id, row) => type.blocks.get(id).lines[row];
  const env = {
    loom_text_begin: () => type.begin(),
    loom_text_span: (text, family, size, weight, flags, color, background, kern) => type.span(string(text), string(family), size, weight, flags, color, background, kern),
    loom_text_attachment: (text, size, width) => type.attachment(string(text), size, width),
    loom_text_end: (max, limit, mode, indent) => type.end(max > 0 ? max : Infinity, limit, mode, indent),
    loom_text_free: id => void type.blocks.delete(id),
    loom_text_lines: id => type.blocks.get(id).lines.length,
    loom_text_truncated: id => Number(type.blocks.get(id).truncated),
    loom_text_ascent: id => type.blocks.get(id).ascent,
    loom_text_descent: id => type.blocks.get(id).descent,
    loom_text_line_width: (id, row) => line(id, row).width,
    loom_text_line_start: (id, row) => type.toByte(type.blocks.get(id), line(id, row).start),
    loom_text_line_end: (id, row) => type.toByte(type.blocks.get(id), line(id, row).end),
    loom_text_x: (id, row, byte) => type.place(id, row, byte),
    loom_text_byte: (id, row, x) => type.byte(id, row, x),
    loom_text_paint(id, row, x, baseline, size, opacity, tinted, color) {
      const block = type.blocks.get(id), width = block?.lines[row]?.width;
      if (width === undefined) return;
      const rise = block.ascent * size, fall = block.descent * size, slack = (rise + fall) * 0.3 + 2;
      sheet.put(writing, [x - slack, baseline - rise - slack, x + width * size + slack, baseline + fall + slack], clip, [row, x, baseline, size, opacity, tinted ? 1 : 0, tinted ? color : 0], block);
    },
    loom_clip_push(x, y, w, h) {
      clips.push(clip);
      clip = [Math.max(clip[0], x), Math.max(clip[1], y), Math.min(clip[2], x + w), Math.min(clip[3], y + h)];
    },
    loom_clip_pop() { clip = clips.pop(); },
    loom_gradient(angle) { gradient = [0, angle]; },
    loom_gradient_stop(at, color) { if (gradient) gradient[0] = gradient.push(at, color) / 2 - 1; },
    loom_quad(x, y, w, h, tl, tr, br, bl, color, border, borderColor) {
      if (!(tl > 0 || tr > 0 || br > 0 || bl > 0)) [[x, w], [y, h]] = [edges(x, w), edges(y, h)];
      sheet.put(quad, [x, y, x + w, y + h], clip, [x, y, w, h, tl, tr, br, bl, color, border, borderColor, ...stops()]);
    },
    loom_shadow(x, y, w, h, radius, dx, dy, blur, spread, inside, color) {
      if (inside) return sheet.put(inset, [x, y, x + w, y + h], clip, [x, y, w, h, radius, dx, dy, blur, spread, color]);
      const edge = blur * 1.5 + 2;
      [x, y, w, h] = [x + dx - spread, y + dy - spread, w + spread * 2, h + spread * 2];
      sheet.put(shadow, [x - edge, y - edge, x + w + edge, y + h + edge], clip, [x, y, w, h, Math.max(0, radius + spread), blur, color]);
    },
    loom_path_begin() { [outline, dash, box] = [[], [], none]; },
    loom_path_move(x, y) { outline.push(0, x, y); box = reach(box, x, y); },
    loom_path_line(x, y) { outline.push(1, x, y); box = reach(box, x, y); },
    loom_path_cubic(ax, ay, bx, by, x, y) { outline.push(2, ax, ay, bx, by, x, y); box = reach(reach(reach(box, ax, ay), bx, by), x, y); },
    loom_path_close() { outline.push(3); },
    loom_path_dash(length) { dash.push(length); },
    loom_path_fill(color, odd) { sheet.put(fill, box, clip, [box[0], box[1], box[2] - box[0], box[3] - box[1], color, odd ? 1 : 0, ...stops(), ...drawn()]); },
    loom_path_stroke(color, width, cap, join) {
      const out = width * (join === 0 ? 5 : 1);
      sheet.put(stroke, [box[0] - out, box[1] - out, box[2] + out, box[3] + out], clip, [box[0], box[1], box[2] - box[0], box[3] - box[1], color, width, cap, join, dash.length, ...dash, ...stops(), ...drawn()]);
    },
    loom_cursor(kind) { canvas.style.cursor = ['default', 'pointer', 'text', 'ew-resize', 'ns-resize'][kind] ?? 'default'; },
    loom_image_open: path => images.open(string(path)),
    loom_image_state: id => asked(id)?.state ?? 2,
    loom_image_width: id => asked(id)?.width ?? 0,
    loom_image_height: id => asked(id)?.height ?? 0,
    loom_image_duration: id => asked(id)?.duration ?? 0,
    loom_image_paint(id, time, x, y, w, h, ix, iy, iw, ih, tl, tr, br, bl, tint, opacity) {
      const item = asked(id);
      if (item?.state !== 1 || !item.width) return 0;
      item.shown = true;
      if (item.duration > 0 || item.moving) unsettled = true;
      sheet.put(picture, [x - 1, y - 1, x + w + 1, y + h + 1], clip, [images.moment(item, time), x, y, w, h, ix, iy, iw, ih, tl, tr, br, bl, tint, opacity], item);
      return 1;
    },
    loom_access_active: () => voice()?.asking ? 1 : 0,
    loom_access_node: (id, part, at, label, value, help) => voice().node(Number(id), part, read(new DataView(memory().buffer), at), string(label), string(value), string(help)),
    loom_access_action: name => voice().also(string(name)),
    loom_host_redraw: redraw,
    loom_host_wake: wake,
    loom_host_field(session, text, secure, anchor, caret, markedStart, markedEnd, x, y, w, h) {
      field({ session, text: string(text), secure: Boolean(secure), anchor, caret, frame: [x, y, w, h] });
    },
    loom_host_copy: text => copy(string(text)),
    loom_host_open_url: url => open(string(url)),
    loom_web_event: (name, text) => event(string(name), string(text)),
    loom_web_layer(step, x, y, w, h) {
      if (step === 0) {
        clips.push(clip);
        clip = [Math.max(clip[0], x), Math.max(clip[1], y), Math.min(clip[2], x + w), Math.min(clip[3], y + h)];
        layers.push(clip);
      }
      sheet.put(kinds.layer + step, layers.at(-1), layers.at(-1), []);
      if (step === 2) [clip] = [clips.pop(), layers.pop()];
    },
    loom_web_keep(step, id, x, y) {
      if (step === 0) {
        clips.push(clip);
        fault |= faults();
        [clip, unsettled, glass.missed] = [everywhere, false, false];
        sheet.lift();
      } else if (step === 1) {
        clip = clips.pop();
        rows.set(++last, sheet.lower());
        if (unsettled || glass.missed) return -last;
      } else if (step === 2) {
        laid++;
        sheet.lay(rows.get(id), clip, x, y);
      }
      else rows.delete(id);
      return last;
    },
    loom_web_strip(step, id, x, y, width, from, to) {
      if (step === 0) {
        if (sheet.strip || sheet.lifted || sheet.plain) return 0;
        if (!id) strips.set(id = ++last, new Strip());
        clips.push(clip);
        [clip, unsettled, glass.missed, fault] = [[x, everywhere[1], x + width, everywhere[3]], false, false, 0];
        sheet.open(strips.get(id), x, y, width, [from, to]);
        return id;
      }
      if (step === 1) {
        clip = clips.pop();
        sheet.close();
        return fault | faults();
      }
      if (step === 3) return Number(strips.delete(id));
      if (step === 4) return sheet.lifted ? 0 : sheet.strip.hold([x, y, x + width, y + from], clip);
      if (step === 5) {
        const [left, top, right, bottom] = strips.get(id).holds[width].clip;
        env.loom_clip_push(left + x, top + y, right - left, bottom - top);
        return id;
      }
      const level = strips.get(id).levels[width];
      if (!level) return 0;
      for (const item of level.pictures) item.shown = true;
      sheet.put(kinds.strip, clip, clip, [x, y], level);
      return id;
    },
    loom_web_glass(at, count) {
      return Number(count ? glass.add(new Float32Array(memory().buffer, at, count), clip) : glass.ready);
    },
    loom_web_wallpaper(look, x, y, w, h, phase) {
      const [version, wide, tall] = paper.ready(scale, string(look), w, h, phase);
      sheet.put(wall, [x, y, x + wide, y + tall], clip, [version, x, y, wide, tall]);
    },
    loom_web_input_length: () => input().length,
    loom_web_input_byte: at => input()[at],
  };
  const begin = (width, height, ratio) => {
    [size, scale, clips, layers, clip] = [[width, height], ratio, [], [], [0, 0, width, height]];
    sheet.begin(width, height, ratio);
    glass.begin();
  };
  const finish = () => {
    glass.settle();
    sheet.changes();
    glass.draw();
    return Boolean(watched) && sheet.area.meets([0, size[1] - watched, ...size]);
  };
  return { env, begin, finish, type, sheet, glass, strips, forget() {
    sheet.forget();
    for (const strip of strips.values()) strip.forget();
  }, refresh: () => glass.refresh(), rows: () => [laid - last, last], close: glass.close };
};
