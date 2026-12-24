export const table = entries => {
  const rows = Object.entries(entries).map(([key, value]) => [Buffer.from(key), Buffer.from(value)]).sort(([a], [b]) => Buffer.compare(a, b));
  const head = Buffer.alloc(4 + rows.length * 8), parts = [head];
  let at = head.length;
  head.writeUInt32LE(rows.length);
  rows.forEach(([key, value], row) => {
    head.writeUInt32LE(at, 4 + row * 8);
    head.writeUInt32LE(at + key.length, 8 + row * 8);
    parts.push(key, value);
    at += key.length + value.length;
  });
  return Buffer.concat(parts);
};

const clean = (text, name) => { if (/[\t\n\u001f]/.test(text)) throw new Error(`${name}: a mark of the table inside ${JSON.stringify(text)}`); return text; };
const row = (name, ...parts) => parts.map(part => clean(part === undefined || part === null ? '' : part === true ? '1' : part === false ? '0' : String(part), name)).join('\t');
const each = (entries, make) => table(Object.fromEntries(Object.entries(entries).map(([name, value]) => [name, make(name, value)])));

export const icons = entries => each(entries, (name, { file, tint, plate, flip, mirror, zoom }) => row(name, file, tint, plate, flip, mirror, zoom));
export const themes = entries => each(Object.fromEntries(Object.entries(entries).filter(([, value]) => value.colors)), (name, { colors, fonts, isDark }) =>
  [isDark ? '1' : '0', ...Object.entries(colors).map(([key, color]) => row(name, key, color)), ...Object.entries(fonts).map(([key, [size, weight]]) => row(name, key, size, weight))].join('\n'));
export const functions = libraries => {
  const found = {};
  for (const { name, scope, functions } of libraries) if (scope !== 'host') for (const { name: own, kind, access, optional, returnType, parameters, parameterTypes } of functions) {
    const whole = own.startsWith(`${name}.`) ? own : `${name}.${own}`, list = items => (items ?? []).map(item => clean(item, whole)).join('\u001f');
    (found[whole] ??= []).push([clean(kind, whole), clean(access, whole), optional ?? 0, clean(returnType ?? '', whole), list(parameters), list(parameterTypes)].join('\t'));
  }
  return each(found, (_, lines) => lines.join('\n'));
};
const plain = text => text.replace(/\\(.)/gs, (_, letter) => ({ n: '\n', '"': '"', '\\': '\\' })[letter] ?? `\\${letter}`);
export const strings = text => table(Object.fromEntries([...text.matchAll(/^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";/gm)].map(([, key, value]) => [plain(key), plain(value)])));
