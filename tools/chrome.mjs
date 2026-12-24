import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

export const launch = async (flags = [], seconds = 60) => {
  const program = ['/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/Applications/Chromium.app/Contents/MacOS/Chromium'].find(existsSync);
  const say = line => { console.log(`VERDICT ${line}`); };
  if (!program) {
    say('skipped: Chrome is not installed');
    process.exit(2);
  }
  const profile = mkdtempSync(join(tmpdir(), 'loom-chrome-'));
  const chrome = spawn(program, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--use-angle=metal', '--no-first-run', '--window-size=1240,860', '--force-device-scale-factor=2', ...flags, 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  const gone = () => chrome.kill('SIGKILL');
  process.once('exit', gone);
  for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP', 'SIGALRM', 'SIGPIPE']) process.once(signal, () => process.exit(1));
  for (const fault of ['uncaughtException', 'unhandledRejection']) process.once(fault, error => { console.error(error); finish(`failed: ${error?.message ?? error}`, 1); });
  const broken = [];
  let done = false;
  const finish = (line, code) => {
    if (done) return;
    done = true;
    if (broken.length && !code) [line, code] = [`failed: ${broken.length} errors in the page, the first: ${broken[0].slice(0, 500)}`, 1];
    say(line);
    chrome.once('exit', () => {
      rmSync(profile, { recursive: true, force: true, maxRetries: 5 });
      process.exit(code);
    });
    chrome.kill();
    setTimeout(gone, 2000).unref();
  };
  setTimeout(() => { finish(`failed: no result after ${seconds} s`, 1); setTimeout(() => process.exit(1), 3000).unref(); }, seconds * 1000);
  const endpoint = await new Promise(resolve => {
    let seen = '';
    chrome.stderr.on('data', part => {
      seen += part;
      const found = seen.match(/ws:\/\/[^\s]+/);
      if (found) resolve(found[0]);
    });
  });
  const targets = await (await fetch(`http://${new URL(endpoint).host}/json`)).json();
  const socket = new WebSocket(targets.find(target => target.type === 'page').webSocketDebuggerUrl), waiting = new Map();
  let count = 0;
  socket.onmessage = ({ data }) => {
    const message = JSON.parse(data);
    if (message.method === 'Runtime.exceptionThrown') broken.push(message.params.exceptionDetails.exception?.description ?? message.params.exceptionDetails.text);
    if (message.method === 'Runtime.consoleAPICalled' && (message.params.type === 'error' || message.params.args.some(({ value }) => /is not in/.test(value)))) broken.push(message.params.args.map(({ value, description }) => value ?? description).join(' '));
    if (message.method === 'Inspector.targetCrashed') finish('failed: the page crashed', 1);
    waiting.get(message.id)?.(message);
    waiting.delete(message.id);
  };
  await new Promise(resolve => { socket.onopen = resolve; });
  const call = (method, params = {}) => new Promise(resolve => {
    waiting.set(++count, resolve);
    socket.send(JSON.stringify({ id: count, method, params }));
  });
  const run = async expression => {
    const { result, error } = await call('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
    if (error) throw new Error(error.message);
    if (result.exceptionDetails) throw new Error(result.exceptionDetails.exception?.description ?? result.exceptionDetails.text);
    return result.result.value;
  };
  const steady = async (expression, turns = 5) => {
    try {
      return await run(expression);
    } catch (error) {
      if (turns === 0 || !/navigated or closed|context was destroyed/i.test(error.message)) throw error;
      return steady(expression, turns - 1);
    }
  };
  const visit = async address => {
    await call('Page.navigate', { url: address });
    const trouble = await steady(`new Promise(done => {
      const end = Date.now() + 15000, ask = () => Promise.race([import('/loomen.js').then(() => 'the page is not ready after 15 s', error => error.stack ?? String(error)), new Promise(late => setTimeout(late, 1000, 'the page never finished loading'))]).then(done);
      const look = () => globalThis.loom?.panes.size > 2 ? setTimeout(done, 1500, '') : Date.now() > end ? ask() : setTimeout(look, 50);
      look();
    })`);
    if (trouble) finish(`failed: ${trouble.slice(0, 600)}`, 1);
  };
  await call('Runtime.enable');
  await call('Inspector.enable');
  return { call, run, steady, visit, finish, endpoint };
};
