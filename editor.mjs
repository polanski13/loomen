import { enter, shut, tab } from './keys.mjs';
import { paint } from './source.mjs';

const make = (tag, given) => Object.assign(document.createElement(tag), given);
const wide = line => { let at = 0; for (const letter of line) at += letter === '\t' ? 4 - at % 4 : 1; return at; };

export const editor = (box, picture, changed) => {
  const field = make('textarea', { id: 'field', spellcheck: false, autocapitalize: 'off', autocomplete: 'off', wrap: 'off' }), row = make('div', { id: 'row', hidden: true });
  const fault = make('button', { id: 'fault', type: 'button', hidden: true }), said = make('p', { id: 'said' }), hint = make('p', { id: 'hint', textContent: 'Esc, then Tab, leaves the editor' });
  let wrong, timer, leaving = false;
  field.setAttribute('aria-label', 'Source of the scene');
  field.setAttribute('aria-describedby', 'said hint');
  field.setAttribute('autocorrect', 'off');
  said.setAttribute('role', 'status');
  row.append(document.createElement('span'));
  box.removeAttribute('tabindex');
  box.append(row, field);
  box.after(fault, said, hint);

  const under = () => {
    const { lineHeight, paddingTop } = getComputedStyle(field);
    return parseFloat(paddingTop) + wrong.line * parseFloat(lineHeight);
  };
  const settle = () => {
    if (!fault.hidden) fault.style.top = `${box.offsetTop + Math.max(4, Math.min(box.clientHeight - fault.offsetHeight - 8, under() - box.scrollTop + 2))}px`;
  };
  const clear = () => {
    clearTimeout(timer);
    row.hidden = fault.hidden = true;
    said.textContent = '';
    field.removeAttribute('aria-invalid');
  };
  const show = () => {
    if (!wrong) return;
    const lines = field.value.split('\n'), line = Math.min(wrong.line, lines.length), text = lines[line - 1], before = [...text].slice(0, wrong.column - 1).join(''), word = /^(?:\w+|\S)/.exec(text.slice(before.length))?.[0] ?? ' ';
    wrong.at = lines.slice(0, line - 1).reduce((sum, { length }) => sum + length + 1, 0) + before.length;
    row.style.setProperty('--line', line - 1);
    row.style.setProperty('--from', wide(before));
    row.style.setProperty('--long', Math.max(1, wide(word)));
    fault.textContent = said.textContent = wrong.loose ? wrong.message : `Line ${line}: ${wrong.message}`;
    row.hidden = Boolean(wrong.loose);
    fault.hidden = false;
    field.setAttribute('aria-invalid', 'true');
    settle();
  };
  const update = () => {
    picture.replaceChildren(...paint(`${field.value}\n`));
    clear();
    changed(field.value);
  };
  const put = change => {
    if (!change) return;
    field.focus({ preventScroll: true });
    field.setSelectionRange(change.from, change.to);
    if (!(change.put ? document.execCommand('insertText', false, change.put) : document.execCommand('delete'))) {
      field.setRangeText(change.put, change.from, change.to, 'end');
      update();
    }
    field.setSelectionRange(change.caret, change.until ?? change.caret);
  };
  field.oninput = update;
  field.onblur = () => { leaving = false; };
  field.onkeydown = event => {
    const { key, isComposing, shiftKey, ctrlKey, metaKey, altKey } = event, left = leaving;
    if (key !== 'Shift') leaving = key === 'Escape';
    if (isComposing || ctrlKey || metaKey || altKey) return;
    const { value, selectionStart: from, selectionEnd: to } = field;
    const change = key === 'Tab' && !left ? tab(value, from, to, shiftKey) : key === 'Enter' && !shiftKey ? enter(value, from, to) : '}])'.includes(key) ? shut(value, from, to, key) : undefined;
    if (change || key === 'Tab' && !left) event.preventDefault();
    put(change);
  };
  box.addEventListener('scroll', settle, { passive: true });
  new ResizeObserver(settle).observe(box);
  fault.onclick = () => {
    field.focus();
    field.setSelectionRange(wrong.at, wrong.at);
    box.scrollTop = under() - box.clientHeight / 2;
  };
  return {
    get text() { return field.value; },
    fill(text) {
      field.value = text;
      picture.replaceChildren(...paint(`${text}\n`));
      wrong = undefined;
      clear();
      box.scrollTo(0, 0);
      field.setSelectionRange(0, 0);
    },
    replace(text) { put({ from: 0, to: field.value.length, put: text, caret: 0 }); },
    fault(found, wait = 0) {
      wrong = found;
      clear();
      if (found) timer = setTimeout(show, wait);
    },
    focus: () => field.focus({ preventScroll: true }),
  };
};
