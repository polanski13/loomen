import { spawn, spawnSync } from 'node:child_process';
import { readFileSync, statSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { compare } from './pictures.mjs';
import { serve } from './serve.mjs';

const root = join(import.meta.dirname, '..'), source = join(root, 'tools/webkit/main.swift'), made = join(root, 'build/webkit'), script = join(root, 'build/webkit.js');
const time = path => statSync(path, { throwIfNoEntry: false })?.mtimeMs ?? 0;
if (time(made) < time(source)) {
  const { status, stderr } = spawnSync('xcrun', ['swiftc', '-O', '-o', made, source], { encoding: 'utf8' });
  if (status) {
    console.log(`VERDICT failed: ${stderr.slice(0, 500)}`);
    process.exit(1);
  }
}
writeFileSync(script, `${compare};\n${readFileSync(join(root, 'tools/webkit/check.js'), 'utf8')}`);
const [theme = 'Night'] = process.argv.slice(2), site = await serve(join(root, 'build/demo'));
let said = '';
const check = spawn(made, [`${site}?theme=${theme}`, join(root, 'tools/webkit/clock.js'), script], { stdio: ['ignore', 'pipe', 'ignore'] });
check.stdout.on('data', part => { said += part; });
check.once('exit', () => {
  console.log(said.trim() || 'VERDICT failed: no answer');
  process.exit(said.startsWith('VERDICT ok') ? 0 : 1);
});
