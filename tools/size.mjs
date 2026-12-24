import { readFileSync } from 'node:fs';
import { brotliCompressSync, constants } from 'node:zlib';
const file = readFileSync(process.argv[2]);
const names = ['custom', 'type', 'import', 'function', 'table', 'memory', 'global', 'export', 'start', 'element', 'code', 'data', 'count', 'tag'];
const sizes = {}, kept = [file.subarray(0, 8)];
const leb = at => { let value = 0, shift = 0, byte; do { byte = file[at++]; value += (byte & 127) * 2 ** shift; shift += 7; } while (byte & 128); return [value, at]; };
for (let at = 8; at < file.length;) {
  const start = at, id = file[at++];
  const [size, body] = leb(at);
  let name = names[id];
  if (!id) { const [length, text] = leb(body); name = 'custom ' + file.toString('utf8', text, text + length); } else kept.push(file.subarray(start, body + size));
  sizes[name] = (sizes[name] ?? 0) + size;
  at = body + size;
}
const mb = bytes => (bytes / 1048576).toFixed(2) + ' MB';
const small = Buffer.concat(kept);
console.log(Object.entries(sizes).filter(([, s]) => s > 100_000).map(([n, s]) => `${n} ${mb(s)}`).join(', '));
const packed = brotliCompressSync(small, { params: { [constants.BROTLI_PARAM_QUALITY]: 11, [constants.BROTLI_PARAM_LGWIN]: 24 } });
console.log(`whole ${mb(file.length)}, without names and debug data ${mb(small.length)}, over the network ${mb(packed.length)}`);
const limit = Number(process.argv[3]);
if (limit && packed.length > limit * 1048576) { console.log(`VERDICT failed: ${mb(packed.length)} over the network, the limit is ${limit} MB`); process.exit(1); }
if (limit) console.log(`VERDICT ok: ${mb(packed.length)} over the network, the limit is ${limit} MB`);
