const limit = 200_000;
const through = (bytes, stream) => new Blob([bytes]).stream().pipeThrough(stream);

export const shorten = async text => {
  const bytes = new Uint8Array(await new Response(through(new TextEncoder().encode(text), new CompressionStream('deflate-raw'))).arrayBuffer());
  let line = '';
  for (const byte of bytes) line += String.fromCharCode(byte);
  return btoa(line).replaceAll('+', '-').replaceAll('/', '_').replace(/=+$/, '');
};

export const restore = async code => {
  const bytes = Uint8Array.from(atob(code.replaceAll('-', '+').replaceAll('_', '/')), letter => letter.charCodeAt(0));
  const decoder = new TextDecoder('utf-8', { fatal: true });
  let text = '', size = 0;
  for (const reader = through(bytes, new DecompressionStream('deflate-raw')).getReader();;) {
    const { done, value } = await reader.read();
    if (done) return text + decoder.decode();
    size += value.length;
    if (size > limit) {
      await reader.cancel();
      throw new Error('the screen in the link is too long');
    }
    text += decoder.decode(value, { stream: true });
  }
};
