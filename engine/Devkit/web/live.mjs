const patience = 3000;

export const live = (places, told, { hire = () => new Worker(new URL('compiling.mjs', import.meta.url), { type: 'module' }), wait = patience } = {}) => {
  let worker, timer, next, sent, busy = false;
  const dismiss = () => {
    clearTimeout(timer);
    worker?.terminate();
    worker = undefined;
    busy = false;
  };
  const start = () => {
    const mine = worker = hire();
    busy = true;
    mine.onmessage = ({ data }) => {
      if (mine !== worker) return;
      clearTimeout(timer);
      busy = false;
      if (data.broken) {
        dismiss();
        next = undefined;
        return void told(data);
      }
      told(data.ready ? data : { ...sent, ...data });
      send();
    };
    mine.onerror = event => {
      event.preventDefault?.();
      mine.onmessage({ data: { broken: event.message || 'the compiler did not load' } });
    };
    mine.postMessage(places);
  };
  const send = () => {
    if (busy || next === undefined) return;
    [sent, next, busy] = [next, undefined, true];
    timer = setTimeout(() => {
      dismiss();
      told({ ...sent, error: { line: 1, column: 1, message: 'the compiler took too long' } });
      if (next !== undefined) start();
    }, wait);
    worker.postMessage({ text: sent.text });
  };
  return {
    load() { if (!worker) start(); },
    compile(text, mark) {
      next = { text, mark };
      this.load();
      send();
    },
    close() {
      next = undefined;
      dismiss();
    },
  };
};
