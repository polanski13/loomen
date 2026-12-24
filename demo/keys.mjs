const unit = '    ', open = /[{[(]$/, close = /^[}\])]/;
const lineStart = (text, at) => text.lastIndexOf('\n', at - 1) + 1, indent = line => /^[ \t]*/.exec(line)[0];
const less = line => line.startsWith('\t') ? 1 : Math.min(unit.length, /^ */.exec(line)[0].length);

export const enter = (text, from, to) => {
  const before = text.slice(lineStart(text, from), from), kept = indent(before), deeper = open.test(before.trimEnd());
  if (!deeper) return { from, to, put: `\n${kept}`, caret: from + 1 + kept.length };
  const caret = from + 1 + kept.length + unit.length;
  return { from, to, put: `\n${kept}${unit}${close.test(text.slice(to)) ? `\n${kept}` : ''}`, caret };
};

export const shut = (text, from, to, bracket) => {
  const start = lineStart(text, from), before = text.slice(start, from);
  if (!before || before.trim()) return null;
  const rest = before.slice(less(before));
  return { from: start, to, put: rest + bracket, caret: start + rest.length + 1 };
};

export const tab = (text, from, to, back) => {
  const start = lineStart(text, from);
  if (!back && !text.slice(from, to).includes('\n')) {
    const put = ' '.repeat(unit.length - (from - start) % unit.length);
    return { from, to, put, caret: from + put.length };
  }
  const last = to > from && text[to - 1] === '\n' ? to - 1 : to, stop = text.indexOf('\n', last), end = stop < 0 ? text.length : stop;
  const lines = text.slice(start, end).split('\n'), moved = lines.map(line => back ? line.slice(less(line)) : line && unit + line), put = moved.join('\n');
  if (put === lines.join('\n')) return null;
  const first = moved[0].length - lines[0].length;
  return { from: start, to: end, put, caret: from === to ? Math.max(start, from + first) : start, until: from === to ? undefined : start + put.length };
};
