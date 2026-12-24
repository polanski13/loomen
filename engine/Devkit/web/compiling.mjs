import { compiler } from './compiler.mjs';

const whole = async name => {
  const reply = await fetch(name);
  if (!reply.ok) throw new Error(`${name}: ${reply.status}`);
  return reply;
};
let compile;

onmessage = async ({ data: { code, modules, text } }) => {
  try {
    if (!code) return postMessage(await compile(text));
    const [module, texts] = await Promise.all([whole(code).then(reply => WebAssembly.compileStreaming(reply)), whole(modules).then(reply => reply.json())]), encoder = new TextEncoder();
    compile = await compiler(module, path => path in texts ? encoder.encode(texts[path]) : null);
    postMessage({ ready: true });
  } catch (problem) {
    postMessage({ broken: problem.message });
  }
};
