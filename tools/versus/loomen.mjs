import { open, unpack } from './web/player.mjs';

const code = WebAssembly.compileStreaming(fetch('loom.wasm')), files = unpack(new Uint8Array(await (await fetch('scenes.bin')).arrayBuffer()));
const screen = await open(document.querySelector('canvas'), await code, { files, options: ['/fixtures/inbox.loom', '--theme', 'Night'], event: () => {} });
screen.refresh();
requestAnimationFrame(() => setTimeout(() => performance.mark('seen')));
globalThis.act = (name, value) => {
  screen.set(name, value);
  screen.refresh();
};
