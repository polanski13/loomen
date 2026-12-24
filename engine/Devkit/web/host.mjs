import { answer, zoneOffset } from './format.mjs';

const encoder = new TextEncoder(), decoder = new TextDecoder();

export const loomImports = (files, now = () => Date.now() / 1000) => {
  let sent = [], strings = [], reply = new Uint8Array(0), words = new Int32Array(0);
  const taken = () => {
    const list = strings;
    strings = [];
    return list;
  };
  return {
    put(byte) {
      if (byte >= 0) return void sent.push(byte);
      strings.push(decoder.decode(Uint8Array.from(sent)));
      sent = [];
    },
    text(kind, value) {
      const text = answer(kind, taken(), value);
      if (typeof text !== 'string') return -1;
      reply = encoder.encode(text);
      return reply.length;
    },
    byte: index => reply[index],
    offset: seconds => zoneOffset(taken()[0], seconds),
    file() {
      const found = files(taken()[0]);
      if (!found) return -1;
      const padded = new Uint8Array((found.length + 3) & ~3);
      padded.set(found);
      words = new Int32Array(padded.buffer);
      return found.length;
    },
    word: index => words[index],
    clock: kind => kind ? performance.now() / 1000 : now(),
  };
};
