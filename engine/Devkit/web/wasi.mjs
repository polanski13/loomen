const refused = 8;

export const wasiImports = (memory, { log = console.log, steady = false } = {}) => {
  let next = 0x9e3779b9;
  const view = () => new DataView(memory().buffer), decoder = new TextDecoder();
  const empty = (count, size) => {
    view().setUint32(count, 0, true);
    view().setUint32(size, 0, true);
    return 0;
  };
  return {
    args_get: () => 0,
    args_sizes_get: empty,
    environ_get: () => 0,
    environ_sizes_get: empty,
    fd_close: () => refused,
    fd_fdstat_get: () => refused,
    fd_prestat_get: () => refused,
    fd_prestat_dir_name: () => refused,
    fd_read: () => refused,
    fd_seek: () => refused,
    path_open: () => refused,
    fd_write(file, parts, count, written) {
      let total = 0, text = '';
      for (let part = 0; part < count; part++) {
        const at = view().getUint32(parts + part * 8, true), size = view().getUint32(parts + part * 8 + 4, true);
        text += decoder.decode(new Uint8Array(memory().buffer, at, size));
        total += size;
      }
      log(text.trimEnd());
      view().setUint32(written, total, true);
      return 0;
    },
    proc_exit(code) { throw new Error(`Loom stopped with code ${code}`); },
    random_get(at, size) {
      const bytes = new Uint8Array(memory().buffer, at, size);
      if (!steady) crypto.getRandomValues(bytes);
      else for (let index = 0; index < size; index++) {
        next = Math.imul(next ^ next >>> 15, 0x85ebca6b) + 1 >>> 0;
        bytes[index] = next >>> 24;
      }
      return 0;
    },
  };
};
