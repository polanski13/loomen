import { WASI } from 'node:wasi';
import { readFileSync, statSync } from 'node:fs';
import { loomImports } from '../engine/Devkit/web/host.mjs';
const [file, ...args] = process.argv.slice(2);
const roots = (process.env.LOOM_ROOT ?? '/').split(':');
const files = path => {
  for (const root of roots) {
    try {
      return statSync(root + path).isDirectory() ? new Uint8Array(0) : readFileSync(root + path);
    } catch {}
  }
  return null;
};
const wasi = new WASI({ version: 'preview1', args: ['/LoomRecord', ...args], env: { TZ: process.env.TZ ?? '' } });
const module = await WebAssembly.compile(readFileSync(file));
const instance = await WebAssembly.instantiate(module, { ...wasi.getImportObject(), loom: loomImports(files) });
process.exitCode = wasi.start(instance);
