import { advance, drawn, pictured } from './emoji.mjs';

export const system = '-apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, "Segoe UI", Roboto, sans-serif';
const families = {
  '.SystemUIFont': system,
  '.AppleSystemUIFontRounded': `ui-rounded, "SF Pro Rounded", ".AppleSystemUIFontRounded", ${system}`,
  '.AppleSystemUIFontMonospaced': 'ui-monospace, "SF Mono", Menlo, Consolas, monospace',
};
const apple = new Map([[100, 30.925], [200, 110.725], [300, 274.315], [500, 510], [501, 510], [600, 590], [800, 860], [900, 1000]]);
const precise = 'optimizeLegibility', ellipsis = '\u2026', encoder = new TextEncoder(), graphemes = new Intl.Segmenter(undefined, { granularity: 'grapheme' });
const ideographic = /[\p{sc=Han}\p{sc=Hiragana}\p{sc=Katakana}\p{Extended_Pictographic}]/u;

export const paint = color => `rgba(${color >>> 24},${color >>> 16 & 255},${color >>> 8 & 255},${(color & 255) / 255})`;

const last = (count, fits) => {
  let low = 0, high = count;
  while (low < high) {
    const middle = low + high + 1 >> 1;
    if (fits(middle - 1)) low = middle; else high = middle - 1;
  }
  return low;
};

const breaks = text => {
  const ends = [];
  for (let at = 1; at < text.length; at++) {
    const before = text[at - 1], after = text[at];
    if (/\s/.test(after) || before === '\u00a0') continue;
    const slash = /[/?!|}]/.test(before) && /\p{L}/u.test(after);
    const dash = /[-\u2010\u2013\u2014]/.test(before) && /\p{L}/u.test(after) && at > 1 && !/\s/.test(text[at - 2]);
    if (/\s/.test(before) || dash || slash || ideographic.test(String.fromCodePoint(text.codePointAt(at))) && !/[\ud800-\udbff\u200d]/.test(before)) ends.push(at);
  }
  ends.push(text.length);
  return ends;
};

const clusters = (text, from, to) => [...graphemes.segment(text.slice(from, to))].map(part => from + part.index).concat(to);

const byteMap = text => {
  if (/^[\x00-\x7f]*$/.test(text)) return null;
  const map = new Uint32Array(text.length + 1);
  let bytes = 0;
  for (let at = 0; at < text.length;) {
    const letter = String.fromCodePoint(text.codePointAt(at));
    for (let part = 0; part < letter.length; part++) map[at + part] = bytes;
    bytes += encoder.encode(letter).length;
    at += letter.length;
  }
  map[text.length] = bytes;
  return map;
};

export class Typesetter {
  blocks = new Map();
  faces = new Map();
  next = 0;

  constructor(context) { this.context = context; }

  begin() { [this.text, this.spans, this.base] = ['', [], null]; }

  weight(weight, family) {
    const plain = Math.round(weight);
    if (!(family in families)) return plain;
    return this.fine ? apple.get(plain) ?? plain : plain;
  }

  get fine() {
    return this.exact ??= new Set([500, 510].map(weight => {
      this.look({ font: `${weight} 2048px ${system}`, kern: 0 });
      return this.context.measureText('Hamburg').width;
    })).size > 1;
  }

  pieces(text) {
    if (!pictured.test(text) || !this.fine) return null;
    const made = [];
    for (const { segment } of graphemes.segment(text)) {
      const picture = pictured.test(segment), before = made.at(-1);
      if (before && !picture && !before.picture) before.text += segment; else made.push({ text: segment, picture });
    }
    return made;
  }

  span(text, family, size, weight, flags, color, background, kern) {
    const font = `${flags & 1 ? 'italic ' : ''}${this.weight(weight, family)} ${size}px ${families[family] ?? `"${family}", ${system}`}`;
    this.push(text, { font, size, kern, color: paint(color), background: background & 255 ? paint(background) : null, underline: flags & 2, strike: flags & 4, tabular: flags & 8 });
  }

  attachment(text, size, width) { this.push(text, { font: `${size}px ${system}`, size, kern: 0, attachment: width }); }

  push(text, style) {
    this.base ??= style;
    if (!text) return;
    const start = this.text.length;
    this.text += text;
    this.spans.push({ start, end: this.text.length, style });
  }

  metrics({ font, size }) {
    const face = font.replace(`${size}px`, '2048px');
    if (!this.faces.has(face)) {
      this.look({ font: face, kern: 0 });
      const { fontBoundingBoxAscent: up, fontBoundingBoxDescent: down } = this.context.measureText('x');
      this.faces.set(face, [up / 2048, down / 2048]);
    }
    const [up, down] = this.faces.get(face);
    return { ascent: up * size, descent: down * size };
  }

  look(style, context = this.context) {
    if (context.textRendering !== precise) context.textRendering = precise;
    context.font = style.font;
    context.letterSpacing = `${style.kern}px`;
  }

  width(style, text) {
    if (style.attachment !== undefined) return text ? style.attachment : 0;
    if (!text) return 0;
    const pieces = this.pieces(text);
    this.look(style);
    if (!pieces) return this.context.measureText(text).width;
    return pieces.reduce((sum, { text, picture }) => sum + (picture ? advance(style.size) + style.kern : this.context.measureText(text).width), 0);
  }

  shape(start, end) {
    const line = { start, end, width: 0, segments: [] };
    for (const span of this.spans) {
      if (span.end <= start || span.start >= end) continue;
      const from = Math.max(span.start, start), text = this.text.slice(from, Math.min(span.end, end)).replace(/[\r\n]/g, '\u200b');
      const width = this.width(span.style, text);
      line.segments.push({ x: line.width, width, start: from, length: text.length, text, style: span.style });
      line.width += width;
    }
    return line;
  }

  x(line, index) {
    for (const part of line.segments) {
      if (index >= part.start + part.length) continue;
      return part.x + this.width(part.style, part.text.slice(0, Math.max(0, index - part.start)));
    }
    const end = line.segments.at(-1);
    return end ? end.x + end.width : 0;
  }

  joined(line, index) {
    const part = line.segments.find(({ start, length }) => index > start && index < start + length);
    if (!part || part.style.attachment !== undefined) return this.x(line, index);
    const at = index - part.start, next = part.text.slice(at, at + 1);
    return part.x + this.width(part.style, part.text.slice(0, at) + next) - this.width(part.style, next);
  }

  tight(from, to) {
    const line = this.shape(from, to), end = this.trimmed(from, to);
    if (end < to) line.width = end > from ? this.joined(line, end) : 0;
    return line;
  }

  trimmed(from, to) { return from + this.text.slice(from, to).trimEnd().length; }

  dots(x, index) {
    const span = this.spans.find(span => index < span.end) ?? this.spans.at(-1), style = { ...span.style, attachment: undefined };
    return { x, width: this.width(style, ellipsis), start: index, length: 0, text: ellipsis, style };
  }

  truncate(from, to, max, mode) {
    const whole = this.shape(from, to), room = Math.max(0, max - this.dots(0, from).width), cuts = clusters(this.text, from, to);
    const head = room => cuts[Math.max(0, last(cuts.length, at => this.x(whole, cuts[at]) <= room) - 1)];
    const tail = room => cuts[Math.min(cuts.length - 1, last(cuts.length, at => whole.width - this.x(whole, cuts[at]) > room))];
    const [left, edge] = mode === 1 ? [head(room / 2), tail(room / 2)] : mode === 2 ? [from, tail(room)] : [head(room), to];
    const right = edge + this.text.slice(edge, to).search(/\S|$/), kept = this.trimmed(from, left), line = this.shape(from, kept);
    line.width = this.joined(whole, kept);
    const dots = this.dots(line.width, Math.min(left, Math.max(from, to - 1)));
    line.segments.push(dots);
    line.width += dots.width;
    if (right < to) {
      const rest = this.shape(right, to);
      for (const part of rest.segments) line.segments.push({ ...part, x: part.x + line.width });
      line.width += rest.width;
    }
    return Object.assign(line, { start: from, end: to });
  }

  end(max, limit, mode, indent) {
    const { text } = this, lines = [];
    if (!limit && (mode === 1 || mode === 2)) limit = 1;
    let truncated = false, start = 0;
    paragraphs: while (true) {
      const mark = text.indexOf('\n', start), stop = mark < 0 ? text.length : mark, whole = this.shape(start, stop);
      if (!start && stop === text.length && !/\s$/.test(text) && whole.width <= Math.max(0, max - indent) + 0.002) {
        lines.push(whole);
        break;
      }
      const ends = breaks(text.slice(start, stop)).map(end => end + start);
      let from = start;
      while (true) {
        const room = Math.max(0, max - (lines.length ? 0 : indent)) + 0.002, origin = this.x(whole, from);
        const fits = end => this.joined(whole, this.trimmed(from, end)) - origin <= room, final = lines.length + 1 === limit;
        if (fits(stop)) {
          if (final && stop < text.length && mode !== 3) {
            const rest = this.shape(from, text.length);
            lines.push(rest.width < room ? rest : this.truncate(from, text.length, room, mode));
            truncated = true;
          } else {
            lines.push(this.tight(from, stop));
          }
          break;
        }
        if (final && mode !== 3) {
          lines.push(this.truncate(from, text.length, room, mode));
          truncated = true;
          break paragraphs;
        }
        const left = ends.filter(end => end > from), count = last(left.length, at => fits(left[at]));
        let end = left[count - 1];
        if (!count) {
          const cuts = clusters(text, from, stop);
          end = cuts[Math.min(cuts.length - 1, Math.max(1, last(cuts.length, at => fits(cuts[at])) - 1))];
        }
        lines.push(this.tight(from, end));
        from = end;
        if (final || from >= stop) {
          truncated ||= final;
          break;
        }
      }
      if (stop >= text.length || limit && lines.length >= limit) {
        truncated ||= stop < text.length;
        break;
      }
      start = stop + 1;
    }
    const { ascent, descent } = this.metrics(this.base);
    this.blocks.set(++this.next, { lines, truncated, ascent, descent, bytes: byteMap(text) });
    return this.next;
  }

  byte(id, line, x) {
    const block = this.blocks.get(id), row = block.lines[line];
    let index = row.end;
    for (const part of row.segments) {
      if (x >= part.x + part.width) continue;
      const cuts = clusters(part.text, 0, part.text.length), at = cut => this.width(part.style, part.text.slice(0, cut));
      const near = Math.max(0, last(cuts.length, cut => part.x + at(cuts[cut]) <= x) - 1), next = Math.min(cuts.length - 1, near + 1);
      index = part.start + Math.min(part.length, x - part.x - at(cuts[near]) < at(cuts[next]) - (x - part.x) ? cuts[near] : cuts[next]);
      break;
    }
    return this.toByte(block, index);
  }

  toByte(block, index) { return block.bytes ? block.bytes[index] : index; }

  toIndex(block, byte) { return block.bytes ? Math.max(0, last(block.bytes.length, at => block.bytes[at] <= byte) - 1) : byte; }

  place(id, line, byte) {
    const block = this.blocks.get(id);
    return this.x(block.lines[line], this.toIndex(block, byte));
  }

  pictures(context, pieces, style, x) {
    const { size, left, down } = drawn(style.size);
    for (const { text, picture } of pieces) {
      if (picture) {
        context.font = `${size}px ${system}`;
        context.fillText(text, x + left, down - size / 8);
        context.font = style.font;
        x += advance(style.size) + style.kern;
      } else {
        context.fillText(text, x, 0);
        x += this.width(style, text);
      }
    }
  }

  draw(context, block, line, x, baseline, scale, opacity, ink) {
    const row = block.lines[line];
    if (!row) return;
    context.save();
    context.translate(x, baseline);
    if (scale !== 1) context.scale(scale, scale);
    context.globalAlpha *= opacity;
    context.textBaseline = 'alphabetic';
    for (const { x, width, text, style } of row.segments) {
      if (style.attachment !== undefined) continue;
      if (style.background) {
        context.fillStyle = style.background;
        context.beginPath();
        context.roundRect(x, -block.ascent, width, block.ascent + block.descent, 4);
        context.fill();
      }
      context.fillStyle = ink ?? style.color;
      const thickness = Math.max(1, style.size / 14);
      if (style.underline) context.fillRect(x, style.size * 0.12, width, thickness);
      if (style.strike) context.fillRect(x, -style.size * 0.28, width, thickness);
      this.look(style, context);
      const pieces = this.pieces(text);
      if (pieces) this.pictures(context, pieces, style, x); else context.fillText(text, x, 0);
    }
    context.restore();
  }
}
