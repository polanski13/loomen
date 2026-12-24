const wait = time => new Promise(done => setTimeout(done, time)), wrong = [];
let state = 7, pictures = 0, moves = 0;
const random = () => (state = state * 48271 % 2147483647) / 2147483647;
for (let turn = 0; turn < 400 && !performance.getEntriesByName('ready').length; turn++) await wait(20);
if (!performance.getEntriesByName('ready').length) return `failed: the demo did not start, ${faults.join('; ')}`;
const canvas = () => document.querySelector('canvas');
const point = (kind, x, y, type, more) => {
  const box = canvas().getBoundingClientRect();
  canvas().dispatchEvent(new PointerEvent(kind, { bubbles: true, cancelable: true, pointerId: 1, pointerType: type, isPrimary: true, clientX: box.left + x, clientY: box.top + y, button: kind === 'pointermove' ? -1 : 0, ...more }));
};
const click = async (x, y) => {
  point('pointermove', x, y, 'mouse', { buttons: 0 });
  point('pointerdown', x, y, 'mouse', { buttons: 1 });
  point('pointerup', x, y, 'mouse', { buttons: 0 });
  await wait(30);
};
const wheel = (x, y, deltaY) => {
  const box = canvas().getBoundingClientRect();
  canvas().dispatchEvent(new WheelEvent('wheel', { bubbles: true, cancelable: true, clientX: box.left + x, clientY: box.top + y, deltaY: deltaY + 0.25 }));
};
const swipe = async (x, y, by) => {
  point('pointerdown', x, y, 'touch', { buttons: 1 });
  for (let step = 1; step <= 6; step++) {
    await wait(8);
    point('pointermove', x, y + by * step / 6, 'touch', { buttons: 1 });
  }
  point('pointerup', x, y + by, 'touch', { buttons: 0 });
  await wait(60);
};
for (const { id } of loomen.scenes) {
  location.hash = id;
  for (let turn = 0; turn < 200 && !(document.getElementById(`tab-${id}`).ariaSelected === 'true' && loomen.screen); turn++) await wait(10);
  await wait(200);
  const { clientWidth: wide, clientHeight: tall } = canvas();
  for (let round = 0; round < 12; round++) {
    const x = 4 + random() * (wide - 8), y = 4 + random() * (tall - 8), kind = random();
    if (kind < 0.35) for (let step = 0; step < 4; step++) wheel(x, y, (random() - 0.4) * 900);
    else if (kind < 0.7) await swipe(x, y, (random() - 0.6) * 500);
    else await click(x, y);
    moves++;
    await wait(random() * 120);
    const { points, most, place, blank } = compare();
    pictures++;
    if (blank) wrong.push(`${id} is blank after ${round + 1} actions`);
    if (points > 40 && most > 64 || points > 400) wrong.push(`${id} differs in ${points} points by up to ${most} near ${place} after ${round + 1} actions`);
  }
}
location.hash = 'inbox';
await wait(400);
await click(180, 90);
const first = loomen.screen.value('chosen');
await click(180, 90 + 133);
if (first !== 0 || loomen.screen.value('chosen') !== 2) wrong.push(`clicks choose rows ${first} and ${loomen.screen.value('chosen')}`);
await swipe(180, 500, -300);
await wait(2500);
await click(180, 200);
if (loomen.screen.value('chosen') < 8) wrong.push(`a flick only reaches row ${loomen.screen.value('chosen')}`);
location.hash = 'player';
await wait(400);
for (const key of [' ', 'ArrowRight']) canvas().dispatchEvent(new KeyboardEvent('keydown', { key, code: key, bubbles: true, cancelable: true }));
await wait(200);
if (loomen.screen.value('playing') !== false || loomen.screen.value('current') !== 1) wrong.push('space and the arrow do not reach the player');
{
  const find = id => document.getElementById(id), until = async (truth, name) => {
    for (let turn = 0; turn < 300; turn++) if (truth()) return; else await wait(20);
    wrong.push(`${name} did not happen`);
  };
  const type = (from, to, text) => {
    find('field').focus();
    find('field').setSelectionRange(from, to);
    document.execCommand('insertText', false, text);
  };
  find('edit').click();
  await until(() => find('field') && !/loading/.test(find('name').textContent), 'loading the editor');
  const source = find('field').value, title = source.indexOf('Library');
  type(title, title + 7, 'Records');
  await until(() => location.hash.startsWith('#player~') && find('field').value.includes('Records'), 'a change');
  if (loomen.screen.value('current') !== 1) wrong.push('a change forgets the song');
  await wait(300);
  const { points, blank } = compare();
  if (points > 4 || blank) wrong.push(`after a change ${points} points are not as drawn from nothing`);
  type(0, 0, 'Tex(');
  await until(() => !find('fault').hidden && find('fault').textContent.startsWith('Line 1: '), 'showing a mistake');
  find('reset').click();
  await until(() => find('field').value === source && location.hash === '#player' && find('fault').hidden, 'going back to the original');
}
{
  await loomen.show('controls');
  await wait(1200);
  const voice = () => loomen.screen.voice(), item = (role, label) => [...voice().nodes.values()].find(one => one.role === role && one.label === label), body = one => voice().made.get(one.key).element;
  const press = (element, key) => element.dispatchEvent(new KeyboardEvent('keydown', { key, code: key, bubbles: true, cancelable: true }));
  if (voice().order.length !== 12) wrong.push(`${voice().order.length} stops for Tab instead of 12`);
  const sound = body(item('switch', 'Notifications'));
  sound.focus();
  if (document.activeElement !== sound) wrong.push('the switch does not take the focus');
  press(sound, 'Enter');
  await wait(600);
  if (sound.getAttribute('aria-checked') !== 'false') wrong.push('Enter does not turn the switch');
  sound.click();
  await wait(600);
  if (sound.getAttribute('aria-checked') !== 'true') wrong.push('a press from the reader does not turn the switch');
  const slider = [...voice().nodes.values()].find(({ role }) => role === 'slider'), was = slider.now;
  press(body(slider), 'ArrowRight');
  await wait(400);
  if (!(voice().nodes.get(slider.key).now > was)) wrong.push('the arrow does not move the slider');
  body(item('textbox', 'Your name')).focus();
  await wait(400);
  if (document.activeElement.tagName !== 'TEXTAREA' || document.activeElement.getAttribute('aria-label') !== 'Your name') wrong.push('the field does not open for typing');
}
wrong.push(...faults);
return wrong.length ? `failed: ${wrong.length} faults, ${wrong.join('; ').slice(0, 700)}` : `ok: ${pictures} pictures, ${moves} random actions, clicks, flicks, keys and editing in ${document.documentElement.dataset.theme}, WebKit ${navigator.userAgent.match(/WebKit\/(\S+)/)[1]}`;
