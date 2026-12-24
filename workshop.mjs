import { editor } from './editor.mjs';
import { restore, shorten } from './link.mjs';
import { live } from './web/live.mjs';

const pause = 500;

export const workshop = ({ find, redraw, tell, drawn }) => {
  const places = new Map();
  let scene, original, timer, loaded = false, visit = 0, damaged = false;
  const say = () => {
    const count = desk.text.trimEnd().split('\n').length, changed = desk.text !== original;
    find('name').textContent = `${scene.id}.loom, ${count} lines${changed ? ', changed' : ''}${loaded ? '' : ', loading the compiler'}`;
    find('reset').hidden = find('link').hidden = !changed;
  };
  const save = async () => {
    clearTimeout(timer);
    const about = scene, text = desk.text, place = text === original ? about.id : `${about.id}~${await shorten(text)}`;
    if (about !== scene || text !== desk.text) return;
    places.set(about.id, place);
    if (location.hash.slice(1) !== place) history.replaceState(history.state, '', `#${place}`);
  };
  const work = live({ code: new URL('compiler.wasm', import.meta.url).href, modules: new URL('modules.json', import.meta.url).href }, ({ ready, broken, text, mark, bytes, error }) => {
    loaded = !broken;
    say();
    if (broken) return desk.fault({ line: 1, column: 1, loose: true, message: `The compiler did not load: ${broken}. Change the code to try again.` });
    if (ready || mark !== visit || error && text !== desk.text) return;
    if (bytes) {
      if (text === desk.text && !damaged) desk.fault();
      return void redraw(bytes);
    }
    desk.fault({ ...error, message: error.message.replace('module imports require a resolver', 'only the built-in loom: modules can be imported here') }, drawn() ? pause : 0);
    if (!drawn()) tell(`Line ${error.line} has a mistake. Correct it to see the picture.`);
  });
  const desk = editor(find('code'), find('source'), text => {
    damaged = false;
    say();
    clearTimeout(timer);
    timer = setTimeout(save, 300);
    work.compile(text, visit);
  });
  find('edit').hidden = true;
  find('reset').onclick = () => desk.replace(original);
  return {
    get text() { return desk.text; },
    async take(next, source, changed) {
      let text = source, lost;
      if (changed) {
        tell(loaded ? '' : 'Loading the compiler');
        await restore(changed).then(found => { text = found; }, problem => { lost = problem; });
      }
      clearTimeout(timer);
      [scene, original, damaged] = [next, source, Boolean(lost)];
      visit++;
      desk.fill(text);
      if (lost) desk.fault({ line: 1, column: 1, loose: true, message: 'The link is damaged. This is the original screen.' });
      places.set(scene.id, text === source ? scene.id : `${scene.id}~${changed}`);
      if (changed) work.compile(text, visit); else work.load();
      say();
    },
    async link() {
      await save();
      return location.href;
    },
    place: id => places.get(id),
    focus: () => desk.focus(),
  };
};
