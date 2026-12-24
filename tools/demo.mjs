import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { brotliCompressSync, constants } from 'node:zlib';

const root = join(import.meta.dirname, '..'), demo = join(root, 'demo'), web = join(root, 'engine/Devkit/web'), pack = join(root, 'build/pack'), site = join(root, 'build/demo'), modules = join(root, 'engine/Sources/LoomCompiler/Docs/modules');
for (const [file, tool] of [[join(root, 'build/LoomWeb.wasm'), 'tools/build.sh'], [join(root, 'build/LoomCompile.wasm'), 'tools/compiler.sh'], [join(web, 'glsl.mjs'), 'node tools/shaders.mjs']]) {
  if (existsSync(file)) continue;
  console.log(`VERDICT failed: no ${file}, run ${tool} first`);
  process.exit(1);
}
rmSync(site, { recursive: true, force: true });
mkdirSync(site, { recursive: true });

const files = new Map([['/assets/icons', Buffer.alloc(0)], ['/assets/icons/icons.json', readFileSync(join(demo, 'icons/icons.json'))]]);
for (const [folder, place] of [['fixtures', '/fixtures'], ['assets/icons', '/assets/icons']]) {
  for (const name of readdirSync(join(pack, folder)).sort()) {
    files.set(`${place}/${name}`, readFileSync(join(pack, folder, name)));
    files.set(`${place}/${name.replace(/\.bin$/, '')}`, Buffer.alloc(0));
  }
}
const index = {}, parts = [];
let end = 0;
for (const [path, bytes] of files) {
  index[path] = [end, bytes.length];
  parts.push(bytes);
  end += bytes.length;
}
const head = Buffer.from(JSON.stringify(index)), size = Buffer.alloc(4);
size.writeUInt32LE(head.length);
writeFileSync(join(site, 'scenes.bin'), Buffer.concat([size, head, ...parts]));

for (const name of readdirSync(demo).filter(name => /\.(html|css|mjs)$/.test(name))) cpSync(join(demo, name), join(site, name));
cpSync(join(demo, 'screens'), join(site, 'screens'), { recursive: true });
cpSync(web, join(site, 'web'), { recursive: true, filter: path => path === web || path.endsWith('.mjs') });
cpSync(join(root, 'build/LoomWeb.wasm'), join(site, 'loom.wasm'));
cpSync(join(root, 'build/LoomCompile.wasm'), join(site, 'compiler.wasm'));
writeFileSync(join(site, 'modules.json'), JSON.stringify(Object.fromEntries(readdirSync(modules).filter(name => name.endsWith('.loom')).sort().map(name => [`/Docs/modules/${name}`, readFileSync(join(modules, name), 'utf8')]))));
const scenes = JSON.parse(readFileSync(join(demo, 'scenes.json'), 'utf8'));
for (const scene of scenes) scene.lines = readFileSync(join(demo, 'screens', `${scene.id}.loom`), 'utf8').trimEnd().split('\n').length;
writeFileSync(join(site, 'scenes.json'), JSON.stringify(scenes));

const later = /^(compiler\.wasm|modules\.json|(workshop|editor|keys|link)\.mjs|web\/(compiler|compiling|live)\.mjs)$/;
let sent = 0, edit = 0;
for (const name of readdirSync(site, { recursive: true }).filter(name => /\.(html|css|mjs|json|bin|wasm|loom)$/.test(name))) {
  const quality = process.env.QUICK && name.endsWith('.wasm') ? 5 : 11;
  const small = brotliCompressSync(readFileSync(join(site, name)), { params: { [constants.BROTLI_PARAM_QUALITY]: quality } });
  writeFileSync(join(site, `${name}.br`), small);
  if (later.test(name)) edit += small.length; else if (!name.startsWith('screens/')) sent += small.length;
}
console.log(`VERDICT ok: ${scenes.length} scenes, ${(sent / 1e6).toFixed(2)} MB over the network, ${(edit / 1e6).toFixed(2)} MB more for editing`);
