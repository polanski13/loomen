import { fingers } from './touch.mjs';
import { typing } from './typing.mjs';

const apple = /Mac|iPhone|iPad/.test(globalThis.navigator?.platform ?? ''), none = 0xffffffff;
const names = { Enter: 'enter', Backspace: 'backspace', Delete: 'delete', ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down', Home: 'home', End: 'end', Tab: 'tab', Escape: 'escape', PageUp: 'pageup', PageDown: 'pagedown' };
const held = event => event.shiftKey | event.ctrlKey << 1 | event.altKey << 2 | event.metaKey << 3 | (apple ? event.metaKey : event.ctrlKey) << 4 | event.repeat << 5;
const buttons = [0, 2, 1];

export const notched = (event, mac = apple) => event.deltaMode !== 0 || (mac ? event.deltaY * 2 % 1 !== 0 : event.deltaX === 0 && Math.abs(event.deltaY) >= 100 && event.deltaY % 1 === 0);

export const glide = (left, seconds) => {
  const rest = left * Math.exp(-seconds / 0.045);
  return Math.abs(rest) < 0.5 ? 0 : rest;
};

export const counting = () => {
  let clicks = 0, last = { time: 0, x: 0, y: 0 };
  return event => {
    const near = event.timeStamp - last.time < 400 && Math.hypot(event.clientX - last.x, event.clientY - last.y) < 5;
    clicks = near ? clicks + 1 : 1;
    last = { time: event.timeStamp, x: event.clientX, y: event.clientY };
    return clicks;
  };
};

export const listen = (canvas, send, keyboard, target = canvas, quiet = false) => {
  const stop = new AbortController(), entry = document.createElement('textarea'), typed = typing(), { signal } = stop;
  let session = 0, composing = false;
  const mouse = (kind, event, button, clicks) => {
    const box = canvas.getBoundingClientRect();
    send('', api => api.loom_web_mouse(kind, event.clientX - box.left, event.clientY - box.top, button, clicks, held(event)));
  };
  const on = (target, name, act, options) => target.addEventListener(name, act, { signal, ...options });
  const place = event => {
    const box = canvas.getBoundingClientRect();
    return [event.pointerId, event.clientX - box.left, event.clientY - box.top, event.timeStamp];
  };
  const finger = fingers({
    touch: (kind, x, y, dx, dy) => send('', api => api.loom_web_touch(kind, x, y, dx, dy)) ?? 0,
    mouse: (kind, { x, y }, clicks) => send('', api => api.loom_web_mouse(kind, x, y, kind ? 0 : 1, clicks, 0)),
    later: (act, ms) => {
      const timer = setTimeout(act, ms);
      return () => clearTimeout(timer);
    },
    frame: act => requestAnimationFrame(now => signal.aborted || act(now)),
  });
  const count = counting();
  let clicks = 0, tapped = false;
  const touched = event => event.pointerType === 'touch';
  on(target, 'touchmove', event => {
    const [touch] = event.touches, box = canvas.getBoundingClientRect();
    if (event.cancelable && finger.claims(touch.clientX - box.left, touch.clientY - box.top)) event.preventDefault();
  }, { passive: false });
  on(target, 'touchend', event => { if (tapped && event.cancelable) event.preventDefault(); }, { passive: false });
  on(target, 'pointercancel', event => { if (touched(event)) finger.cancel(event.pointerId); });
  const wipe = () => {
    entry.value = '';
    typed.clear();
  };
  on(target, 'pointerdown', event => {
    if (!composing) wipe();
    if (touched(event)) {
      tapped = false;
      return void finger.down(...place(event));
    }
    clicks = count(event);
    target.setPointerCapture(event.pointerId);
    event.preventDefault();
    mouse(1, event, buttons[event.button] ?? 3, clicks);
    if (session) entry.focus({ preventScroll: true }); else if (!quiet) canvas.focus({ preventScroll: true });
  });
  on(target, 'pointermove', event => touched(event) ? finger.move(...place(event)) : mouse(0, event, event.buttons & 1, 0));
  on(target, 'pointerup', event => {
    if (!touched(event)) return mouse(2, event, buttons[event.button] ?? 3, clicks);
    tapped = finger.up(...place(event));
    if (!tapped) return;
    if (session) entry.focus({ preventScroll: true }); else if (!quiet) canvas.focus({ preventScroll: true });
  });
  on(target, 'pointerleave', event => { if (!touched(event)) mouse(3, event, 0, 0); });
  on(target, 'contextmenu', event => event.preventDefault());
  const scroll = (x, y, dx, dy, precise) => send('', api => api.loom_web_scroll(x, y, -dx, -dy, precise));
  let rolling = null;
  const roll = now => {
    if (signal.aborted || !rolling) return;
    const { x, y, dx, dy, time } = rolling, seconds = Math.min(0.05, Math.max(0.001, (now - time) / 1000));
    Object.assign(rolling, { dx: glide(dx, seconds), dy: glide(dy, seconds), time: now });
    scroll(x, y, dx - rolling.dx, dy - rolling.dy, false);
    if (rolling.dx || rolling.dy) requestAnimationFrame(roll); else rolling = null;
  };
  on(target, 'wheel', event => {
    event.preventDefault();
    const box = canvas.getBoundingClientRect(), step = event.deltaMode === 1 ? 20 : event.deltaMode === 2 ? box.height : 1;
    const x = event.clientX - box.left, y = event.clientY - box.top, dx = event.deltaX * step, dy = event.deltaY * step;
    if (!notched(event)) {
      rolling = null;
      return scroll(x, y, dx, dy, true);
    }
    if (!rolling) requestAnimationFrame(roll);
    const turned = rolling && rolling.dy * dy < 0;
    rolling = { x, y, dx: (rolling?.dx ?? 0) + dx, dy: (turned ? 0 : rolling?.dy ?? 0) + dy, time: rolling?.time ?? performance.now() };
  }, { passive: false });
  const key = event => {
    if (composing || event.isComposing) return;
    const command = apple ? event.metaKey : event.ctrlKey, letter = event.code.replace(/^Key/, '').toLowerCase();
    const name = names[event.key] ?? (event.key === ' ' && event.target !== entry ? 'space' : command && 'acxz'.includes(letter) ? letter : null);
    if (!name) return;
    if (name === 'tab' && (event.target === entry ? keyboard.leave() : keyboard.enter())) return;
    event.preventDefault();
    typed.settle();
    send(name, api => api.loom_web_key(held(event)));
  };
  for (const place of [canvas, entry]) {
    on(place, 'keydown', key);
    for (const [name, letter] of [['copy', 'c'], ['cut', 'x']]) on(place, name, event => {
      event.preventDefault();
      send(letter, api => api.loom_web_key(apple ? 24 : 18));
    });
  }
  on(entry, 'compositionstart', () => { composing = true; });
  on(entry, 'compositionupdate', event => send(event.data, api => api.loom_web_edit(1, session, event.data.length, event.data.length)));
  on(entry, 'compositionend', event => {
    composing = false;
    wipe();
    send(event.data, api => api.loom_web_edit(0, session, none, none));
  });
  on(entry, 'input', event => {
    if (composing || event.isComposing) return;
    const { back, text } = typed.take(entry.value, entry.selectionEnd);
    for (let count = 0; count < back; count++) send('backspace', api => api.loom_web_key(0));
    if (text) send(text, api => api.loom_web_edit(0, session, none, none));
  });
  canvas.tabIndex = 0;
  for (const [name, value] of [['tabindex', '-1'], ['autocapitalize', 'off'], ['autocorrect', 'off'], ['autocomplete', 'off'], ['spellcheck', 'false']]) entry.setAttribute(name, value);
  entry.style.cssText = 'position:absolute;opacity:0;border:0;padding:0;resize:none;outline:0;overflow:hidden;white-space:pre;pointer-events:none;width:1px;height:1em;font-size:16px';
  canvas.after(entry);
  on(canvas, 'focus', () => session && entry.focus({ preventScroll: true }));
  keyboard.show = ({ session: next, frame: [x, y] }) => {
    [entry.style.left, entry.style.top] = [`${canvas.offsetLeft + x}px`, `${canvas.offsetTop + y}px`];
    if (next === session) return false;
    session = next;
    wipe();
    if (session) entry.focus({ preventScroll: true }); else if (document.activeElement === entry) canvas.focus({ preventScroll: true });
    return true;
  };
  Object.assign(keyboard, { entry, key });
  keyboard.name = item => {
    const facts = { 'aria-label': item?.label, 'aria-description': [item?.value, item?.help].filter(Boolean).join(', '), 'aria-multiline': String(item?.code === 11) };
    for (const [name, value] of Object.entries(facts)) if (value) entry.setAttribute(name, value); else entry.removeAttribute(name);
  };
  keyboard.free = () => session && send('', api => api.loom_web_focus());
  keyboard.whole = () => session && send('a', api => api.loom_web_key(16));
  keyboard.type = text => {
    if (!session) return false;
    entry.focus({ preventScroll: true });
    send(text, api => api.loom_web_edit(0, session, none, none));
    return true;
  };
  return () => {
    stop.abort();
    finger.stop();
    entry.remove();
  };
};
