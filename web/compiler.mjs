import { loomImports } from './host.mjs';
import { wasiImports } from './wasi.mjs';

const encoder = new TextEncoder(), decoder = new TextDecoder(), place = '/source.loom';

export const compiler = async (module, files = () => null) => {
  let source, api;
  const start = async () => {
    const instance = await WebAssembly.instantiate(module, { loom: loomImports(path => path === place ? source : files(path)), wasi_snapshot_preview1: wasiImports(() => api.memory) });
    api = instance.exports;
    api._initialize();
  };
  await start();
  return async text => {
    source = encoder.encode(text);
    if (!text.trim()) return { error: { line: 1, column: 1, message: 'the screen is empty' } };
    let size;
    try {
      size = api.loom_compile();
    } catch (problem) {
      await start();
      return { error: { line: 1, column: 1, message: `the compiler stopped: ${problem.message}` } };
    }
    const length = Math.abs(size), words = Int32Array.from({ length: (length + 3) >> 2 }, (_, index) => api.loom_compiled(index)), bytes = new Uint8Array(words.buffer, 0, length);
    if (size > 0) return { bytes };
    const [, line, column, message] = /^(\d+):(\d+):([^]*)$/.exec(decoder.decode(bytes));
    return { error: { line: Number(line), column: Number(column), message } };
  };
};
