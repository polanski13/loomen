import { readFileSync } from 'node:fs';
const file = readFileSync(process.argv[2]);
const leb = at => { let value = 0, shift = 0, byte; do { byte = file[at++]; value += (byte & 127) * 2 ** shift; shift += 7; } while (byte & 128); return [value, at]; };
const code = [], names = new Map(), data = [];
let imported = 0;
const skipLimits = at => { const flag = file[at++]; [, at] = leb(at); if (flag & 1) [, at] = leb(at); return at; };
for (let at = 8; at < file.length;) {
  const id = file[at++]; let size; [size, at] = leb(at); const end = at + size; let count;
  if (id === 2) { [count, at] = leb(at); for (let i = 0; i < count; i++) { let n; [n, at] = leb(at); at += n; [n, at] = leb(at); at += n; const kind = file[at++]; if (kind === 0) { imported++; [, at] = leb(at); } else if (kind === 1) at = skipLimits(at + 1); else if (kind === 2) at = skipLimits(at); else at += 2; } }
  if (id === 10) { [count, at] = leb(at); for (let i = 0; i < count; i++) { let n; [n, at] = leb(at); code.push(n); at += n; } }
  if (id === 0) { let n; [n, at] = leb(at); const name = file.toString('utf8', at, at + n); at += n; if (name === 'name') while (at < end) { const kind = file[at++]; let part; [part, at] = leb(at); const stop = at + part; if (kind === 1) { [count, at] = leb(at); for (let i = 0; i < count; i++) { let index; [index, at] = leb(at); [n, at] = leb(at); names.set(index, file.toString('utf8', at, at + n)); at += n; } } if (kind === 9) { [count, at] = leb(at); for (let i = 0; i < count; i++) { let index; [index, at] = leb(at); [n, at] = leb(at); data.push(file.toString('utf8', at, at + n)); at += n; } } at = stop; } }
  at = end;
}
const owner = name => {
  const swift = name.match(/^\$s(?:Sa|S[a-zA-Z])?(\d+)([A-Za-z_]+)/);
  const module = swift && swift[2].slice(0, Number(swift[1]));
  if (/^\$s8LoomCore|LoomCore/.test(name) && !/LoomCompiler/.test(name)) return 'LoomCore';
  if (/Loom[A-Z]\w+/.test(name)) return name.match(/Loom(?:Compiler|Geometry|Game|CoreAnimation|Web|Desktop|ModelPayload|WireBytes|SIMD|PortableSIMD)/)?.[0] ?? 'LoomCore';
  if (/Foundation|^_?CF|^__CF|NS[A-Z]/.test(name)) return 'Foundation';
  if (/icu|^u[a-z]+_|^_swift_icu/i.test(name)) return 'ICU';
  if (/^\$s/.test(name)) return module && !/^Swift/.test(module) ? module : 'Swift';
  return /^swift/.test(name) ? 'Swift' : 'C and other';
};
const total = new Map();
code.forEach((size, i) => { const key = owner(names.get(i + imported) ?? ''); total.set(key, (total.get(key) ?? 0) + size); });
for (const [key, size] of [...total].sort((a, b) => b[1] - a[1]).slice(0, 14)) console.log(`${(size / 1048576).toFixed(2).padStart(6)} MB  ${key}`);
if (process.argv[3] === '--packed') {
  const { brotliCompressSync, constants } = await import('node:zlib');
  const pack = parts => (brotliCompressSync(Buffer.concat(parts), { params: { [constants.BROTLI_PARAM_QUALITY]: 9, [constants.BROTLI_PARAM_LGWIN]: 24 } }).length / 1048576).toFixed(2);
  const groups = new Map();
  let bodies = [], section = null;
  for (let at = 8; at < file.length;) {
    const id = file[at++]; let size; [size, at] = leb(at); const end = at + size;
    if (id === 11) section = file.subarray(at, end);
    if (id === 10) { let count; [count, at] = leb(at); for (let i = 0; i < count; i++) { let n; [n, at] = leb(at); bodies.push(file.subarray(at, at + n)); at += n; } }
    at = end;
  }
  bodies.forEach((body, i) => { const name = owner(names.get(i + imported) ?? ''); const key = /^(LoomCore|LoomWeb|LoomGame|LoomGeometry|LoomCoreAnimation)$/.test(name) ? 'engine' : name === 'LoomCompiler' ? 'compiler' : name === 'Swift' ? 'Swift' : 'Foundation, ICU and the rest'; groups.has(key) ? groups.get(key).push(body) : groups.set(key, [body]); });
  for (const [key, parts] of groups) console.log(`packed code, ${key}: ${pack(parts)} MB`);
  console.log(`packed data: ${pack([section])} MB`);
}
