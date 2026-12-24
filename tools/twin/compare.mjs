import { readFileSync } from 'node:fs';
const [apple, ours, shown = '5'] = process.argv.slice(2);
const groups = path => new Map(readFileSync(path, 'utf8').split('group\t').slice(1).map(part => {
  const lines = part.split('\n');
  return [lines[0].trim(), lines.slice(1, -1)];
}));
const left = groups(apple), right = groups(ours);
const kindOf = line => line.slice(0, line.indexOf('\t')), answer = line => line.slice(line.lastIndexOf('\t') + 1);
let total = 0, wrong = 0;
for (const [name, mac] of left) {
  const web = right.get(name) ?? [], kinds = new Map();
  const count = (line, sample) => {
    const kind = kindOf(line), row = kinds.get(kind) ?? { total: 0, wrong: 0, samples: [] };
    kinds.set(kind, row);
    row.total++;
    if (!sample) return;
    row.wrong++;
    if (row.samples.length < Number(shown)) row.samples.push(sample);
  };
  if (name === 'members') {
    const known = new Set(web), expected = new Set(mac);
    for (const line of mac) count(line, known.has(line) ? '' : `only Mac  ${line.slice(4)}`);
    for (const line of web) if (!expected.has(line)) count(line, `only ours ${line.slice(4)}`);
  } else {
    if (web.length !== mac.length) console.log(`${name}: ${web.length} answers instead of ${mac.length}`), wrong++;
    for (let i = 0; i < Math.min(mac.length, web.length); i++) count(mac[i], mac[i] === web[i] ? '' : `Mac ${mac[i].slice(kindOf(mac[i]).length + 1)}\n      ours ${answer(web[i])}`);
  }
  for (const [kind, row] of kinds) {
    total += row.total;
    wrong += row.wrong;
    if (row.wrong) console.log(`${kind}: ${row.wrong} of ${row.total} differ\n    ${row.samples.join('\n    ')}`);
  }
}
console.log(`VERDICT ${wrong ? 'failed' : 'ok'}: ${total} answers compared, ${wrong} differ`);
process.exitCode = wrong ? 1 : 0;
