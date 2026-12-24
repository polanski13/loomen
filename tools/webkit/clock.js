globalThis.faults = [];
for (const kind of ['error', 'unhandledrejection']) addEventListener(kind, event => faults.push(String(event.reason?.stack ?? event.reason ?? event.message)));
{
  const source = 'onmessage = ({ data: [id, ms] }) => setTimeout(() => postMessage(id), ms)', acts = new Map();
  const worker = new Worker(URL.createObjectURL(new Blob([source])));
  let count = 0;
  worker.onmessage = ({ data }) => {
    const act = acts.get(data);
    acts.delete(data);
    act?.();
  };
  globalThis.setTimeout = (act, ms = 0, ...rest) => {
    acts.set(++count, () => act(...rest));
    worker.postMessage([count, ms]);
    return count;
  };
  globalThis.clearTimeout = id => { acts.delete(id); };
  globalThis.requestAnimationFrame = act => setTimeout(() => act(performance.now()), 16);
  globalThis.cancelAnimationFrame = clearTimeout;
}
Element.prototype.setPointerCapture = () => {};
