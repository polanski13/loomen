import assert from 'node:assert/strict';
import { test } from 'node:test';
import { live } from '../live.mjs';

const office = () => {
  const hired = [], told = [];
  const hire = () => {
    const worker = { posted: [], postMessage: data => worker.posted.push(data), terminate: () => { worker.gone = true; }, say: data => worker.onmessage({ data }) };
    hired.push(worker);
    return worker;
  };
  return { hired, told, make: wait => live({ code: 'c', modules: 'm' }, data => told.push(data), { hire, wait }) };
};

test('the compiler is loaded only when there is something to compile', () => {
  const { hired, make } = office(), work = make();
  assert.equal(hired.length, 0);
  work.load();
  work.load();
  assert.deepEqual(hired.map(({ posted }) => posted), [[{ code: 'c', modules: 'm' }]]);
  work.compile('a');
  hired[0].say({ ready: true });
  assert.deepEqual(hired[0].posted.at(-1), { text: 'a' });
  work.close();
});

test('while one text is compiled only the last of the others waits', () => {
  const { hired, told, make } = office(), work = make();
  work.compile('a');
  hired[0].say({ ready: true });
  for (const text of ['b', 'c', 'd']) work.compile(text, 7);
  hired[0].say({ bytes: 1 });
  assert.deepEqual(hired[0].posted.slice(1), [{ text: 'a' }, { text: 'd' }]);
  hired[0].say({ bytes: 2 });
  assert.deepEqual(told, [{ ready: true }, { text: 'a', mark: undefined, bytes: 1 }, { text: 'd', mark: 7, bytes: 2 }]);
  work.close();
});

test('a compiler that hangs is replaced and the next text still compiles', async () => {
  const { hired, told, make } = office(), work = make(20);
  work.compile('a');
  hired[0].say({ ready: true });
  work.compile('b');
  await new Promise(done => setTimeout(done, 60));
  assert.equal(hired[0].gone, true);
  assert.match(told.at(-1).error.message, /too long/);
  hired[0].say({ bytes: 1 });
  assert.equal(told.length, 2);
  hired[1].say({ ready: true });
  assert.deepEqual(hired[1].posted.at(-1), { text: 'b' });
  work.close();
});

test('a compiler that did not load is asked for again at the next change', () => {
  const { hired, told, make } = office(), work = make();
  work.compile('a');
  hired[0].onerror({ message: '' });
  assert.deepEqual(told, [{ broken: 'the compiler did not load' }]);
  work.compile('b');
  hired[1].say({ ready: true });
  assert.deepEqual(hired[1].posted.at(-1), { text: 'b' });
  work.close();
});
