import { canvasImports } from './canvas.mjs';
import { edit } from './edit.mjs';
import { loomImports } from './host.mjs';
import { listen } from './input.mjs';
import { Voice } from './voice.mjs';
import { wasiImports } from './wasi.mjs';

const encoder = new TextEncoder();

export const unpack = bytes => {
  const size = new DataView(bytes.buffer, bytes.byteOffset).getUint32(0, true);
  const index = JSON.parse(new TextDecoder().decode(bytes.subarray(4, 4 + size))), start = 4 + size;
  return path => index[path] ? bytes.subarray(start + index[path][0], start + index[path][0] + index[path][1]) : null;
};

export const open = async (canvas, module, { files, more, steady = false, base = '', options = [], target = canvas, quiet = false, under, watched, spoken = true, label, role, rings, event = () => {} }) => {
  let api, voice = null, whole = false, hush = 0, stirred = 0, input = new Uint8Array(0), pending = 0, timer = 0, closed = false, painted = 0, moment = 0, told;
  const memory = () => api.memory, failed = error => { closed = true; event('failed', String(error?.stack ?? error)); };
  const tick = now => {
    pending = 0;
    if (closed) return;
    try {
      const started = performance.now(), { clientWidth: width, clientHeight: height } = canvas;
      api.loom_web_drain();
      if (width && height && canvas.checkVisibility({ visibilityProperty: true })) {
        const ratio = devicePixelRatio;
        surface.begin(width, height, ratio);
        moment = Math.max(moment, now);
        api.loom_web_frame(width, height, ratio, moment / 1000);
        painted++;
        if (voice) stir();
        const changed = surface.finish();
        event('frame', performance.now() - started);
        if (changed) event('beneath');
      }
      const due = api.loom_web_drain();
      if (due >= 0) wake(due);
    } catch (error) { failed(error); }
  };
  const redraw = () => { if (!closed) pending ||= requestAnimationFrame(tick); };
  const wake = seconds => {
    if (seconds <= 0.02) return redraw();
    const at = performance.now() + seconds * 1000;
    if (timer && timer.at <= at) return;
    clearTimeout(timer?.id);
    timer = { at, id: setTimeout(() => { timer = 0; redraw(); }, seconds * 1000) };
  };
  const speak = () => {
    clearTimeout(hush);
    hush = stirred = 0;
    if (closed || !whole) return false;
    try { keyboard.name(voice.sync()); } catch (error) { failed(error); }
    return voice.order.length > 0;
  };
  const stir = () => {
    const now = performance.now();
    stirred ||= now;
    clearTimeout(hush);
    hush = setTimeout(speak, Math.max(0, (voice.eager ? stirred + 16 : Math.min(now + 150, stirred + (voice.made.size ? 2000 : 300))) - now));
  };
  const keyboard = { show() {}, type: () => false, leave: () => Boolean(voice) && !closed && whole && voice.leave(), enter: () => Boolean(voice) && speak() };
  const surface = canvasImports(canvas, {
    memory, base, redraw, wake, event: (kind, value) => { if (kind === 'value') told = JSON.parse(value); else event(kind, value); },
    field: state => { if (keyboard.show(state) && voice) voice.eager = true; },
    copy: text => void navigator.clipboard?.writeText(text),
    open: link => event('link', link),
    input: () => input,
    voice: () => voice,
    under,
    watched,
  });
  const instance = await WebAssembly.instantiate(module, { env: surface.env, loom: loomImports(files), wasi_snapshot_preview1: wasiImports(memory, { steady }) });
  api = instance.exports;
  whole = !Object.keys(api).some(name => name.startsWith('%'));
  const complete = rest => {
    new WebAssembly.Instance(rest, { primary: instance.exports });
    whole = true;
    if (voice) stir();
  };
  if (more) complete(more);
  api._initialize();
  const given = new Map(), send = (text, act) => {
    if (closed) return;
    input = encoder.encode(text);
    try { return act(api); } catch (error) { failed(error); } finally { redraw(); }
  };
  if (!send(options.join('\n'), api => api.loom_web_open())) throw new Error('the screen did not open');
  const stop = listen(canvas, send, keyboard, target, quiet), watch = new ResizeObserver(redraw);
  if (spoken) {
    voice = new Voice(canvas, {
      label, role, rings,
      ask: () => api.loom_web_describe(),
      act: (item, action, value = NaN) => (voice.eager = true) && send('', api => api.loom_web_perform(item.id, item.part, action, value)),
      ring: item => closed || api.loom_web_ring(item?.id ?? 0, item?.part ?? 0),
      key: keyboard.key, freed: keyboard.free, whole: keyboard.whole, named: keyboard.name,
      settle: () => {
        if (pending) {
          cancelAnimationFrame(pending);
          tick(performance.now());
        }
        if (hush) speak();
      },
    });
    canvas.nextSibling.after(voice.layer);
  }
  watch.observe(canvas);
  return {
    complete,
    size: [api.loom_web_size(0), api.loom_web_size(1)],
    frames: () => painted,
    rows: () => surface.rows(),
    drawing: () => surface,
    memory: () => api.memory.buffer.byteLength,
    redraw,
    refresh() {
      if (closed) return;
      const started = performance.now();
      if (!pending && surface.refresh()) return void event('frame', performance.now() - started);
      cancelAnimationFrame(pending);
      tick(started);
    },
    reload(next = options) {
      surface.forget();
      return Boolean(send(next.join('\n'), api => api.loom_web_reload()));
    },
    dress(theme) {
      surface.forget();
      return send(theme, api => api.loom_web_dress());
    },
    call: (name, ...values) => send(`${name}\n${JSON.stringify(values)}`, api => api.loom_web_call()),
    amend(name, value, animation = 0) {
      const old = given.get(name);
      given.set(name, value);
      if (old === undefined || !send(`${name}\n${JSON.stringify(edit(old, value))}`, api => api.loom_web_amend(animation))) this.set(name, value, animation);
    },
    set: (name, value, animation = 0) => send(`${name}\n${JSON.stringify(value)}`, api => api.loom_web_set(animation)),
    teach: (name, answers) => send(`${name}\n${JSON.stringify(answers)}`, api => api.loom_web_teach()),
    answer: (name, value, id) => send(`${name}${id ? `#${id}` : ''}\n${JSON.stringify(value)}`, api => api.loom_web_answer()),
    end: (slot, seconds = 0) => send(`${slot}/end\n${seconds}`, api => api.loom_web_slide()),
    top: (slot, seconds = 0) => send(`${slot}/top\n${seconds}`, api => api.loom_web_slide()),
    reach: (slot, offset, seconds = 0) => send(`${slot}/to\n${JSON.stringify([seconds, offset])}`, api => api.loom_web_slide()),
    measure: (slot, width = 0) => [0, 1].map(axis => send(slot, api => api.loom_web_measure(axis, width))),
    spot: id => {
      const [x, y, w, h] = [0, 1, 2, 3].map(side => { input = encoder.encode(id); return api.loom_web_spot(side); });
      return Number.isNaN(x) ? null : { x, y, w, h };
    },
    voice: () => voice,
    focus: name => send(name, api => api.loom_web_focus()),
    shake: name => send(name, api => api.loom_web_shake()),
    type: text => keyboard.type(text),
    value: name => { told = undefined; send(name, api => api.loom_web_value()); return told; },
    scrolled: id => { input = encoder.encode(id); return api.loom_web_scrolled(); },
    close() {
      closed = true;
      cancelAnimationFrame(pending);
      clearTimeout(timer?.id);
      clearTimeout(hush);
      voice?.close();
      watch.disconnect();
      surface.close();
      stop();
    },
  };
};
