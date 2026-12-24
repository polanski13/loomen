import { execFile, execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, relative } from 'node:path';
import { compiler } from '../engine/Devkit/web/compiler.mjs';

const root = join(import.meta.dirname, '..'), [broken = '300', seed = '1', tool = join(root, 'build/record')] = process.argv.slice(2);
const native = execFileSync('find', [tool, '-type', 'f', '-name', 'LoomRecord', '-perm', '+111', '-not', '-path', '*dSYM*'], { encoding: 'utf8' }).split('\n')[0];
if (!native) {
  console.log('VERDICT failed: no compiler for the Mac, run tools/pack.sh first');
  process.exit(1);
}
const compile = await compiler(await WebAssembly.compile(readFileSync(join(root, 'build/LoomCompile.wasm'))), path => { try { return readFileSync(join(root, 'engine/Sources/LoomCompiler', path)); } catch { return null; } });
const screens = ['engine', 'demo'].flatMap(place => readdirSync(join(root, place), { recursive: true }).filter(name => name.endsWith('.loom')).map(name => join(root, place, name)));
const folder = mkdtempSync(join(tmpdir(), 'loom-compiler-')), decoder = new TextDecoder();
let state = Number(seed), count = 0;
const random = top => { state = state * 48271 % 2147483647; return state % top; };
const onMac = text => new Promise(done => {
  const place = join(folder, String(count++)), file = join(place, 'a.loom');
  mkdirSync(place);
  writeFileSync(file, text);
  execFile(native, ['--pack', join(place, 'out'), file], { env: { ...process.env, SWIFT_BACKTRACE: 'enable=no' }, maxBuffer: 1 << 26 }, (error, out, said) => {
    if (!error) return done(readFileSync(join(place, 'out/fixtures/a.loom.bin')));
    done(/a\.loom:(\d+:\d+: [^]*?)\n?$/.exec(said.trimEnd())?.[1] ?? `1:1: ${/top level: (.*)/.exec(said)?.[1] ?? said.slice(0, 300)}`);
  });
});
const spoil = text => {
  const lines = text.split('\n'), at = random(lines.length), from = random(text.length);
  return [() => lines.toSpliced(at, 1).join('\n'), () => text.slice(0, from) + text.slice(from + 1 + random(6)), () => text.slice(0, from) + ['{', '}', '(', ')', '"', ',', '.', '[', ' = ', '0', 'x', '\\('][random(12)] + text.slice(from), () => lines.toSpliced(at, 0, lines[random(lines.length)]).join('\n')][random(4)]();
};
const texts = screens.map(file => [relative(root, file), readFileSync(file, 'utf8')]), work = [...texts], wrong = [];
while (work.length < texts.length + Number(broken)) { const [name, text] = texts[random(texts.length)]; work.push([`${name}, spoiled`, spoil(text)]); }
let same = 0, mistakes = 0, elsewhere = 0;
const queue = work.values();
await Promise.all(Array.from({ length: 6 }, async () => {
  for (const [name, text] of queue) {
    const mac = await onMac(text), { bytes, error } = await compile(text), web = error ? `${error.line}:${error.column}: ${error.message}` : bytes;
    if (typeof mac === 'string' && typeof web === 'string' && mac === web) mistakes++;
    else if (typeof mac !== 'string' && typeof web !== 'string' && Buffer.compare(mac, web) === 0) same++;
    else if (/module imports require a resolver$/.test(web)) elsewhere++;
    else wrong.push(`${name}: the Mac gives ${typeof mac === 'string' ? mac.slice(0, 140) : `${mac.length} bytes`}, the browser ${typeof web === 'string' ? web.slice(0, 140) : `${web.length} bytes`}`);
  }
}));
rmSync(folder, { recursive: true, force: true });
for (const line of wrong.slice(0, 10)) console.log(line);
console.log(wrong.length ? `VERDICT failed: ${wrong.length} of ${work.length} differ` : `VERDICT ok: ${same} screens are the same to the byte, ${mistakes} mistakes are told in the same words, ${elsewhere} import other files`);
process.exit(wrong.length ? 1 : 0);
