import { readFileSync, writeFileSync } from 'node:fs';

const [from, to, list, report] = process.argv.slice(2), file = readFileSync(from);
const fail = text => { console.log(`VERDICT failed: ${text}`); process.exit(1); };
const leb = at => {
  let value = 0, scale = 1, byte;
  do {
    byte = file[at++];
    value += (byte & 127) * scale;
    scale *= 128;
  } while (byte & 128);
  return [value, at];
};
const uleb = value => {
  const bytes = [];
  do {
    bytes.push(value % 128 + (value > 127 ? 128 : 0));
    value = Math.floor(value / 128);
  } while (value);
  return Buffer.from(bytes);
};
const reader = at => ({
  at,
  number() { const [value, next] = leb(this.at); this.at = next; return value; },
  byte() { return file[this.at++]; },
  text() { const size = this.number(); this.at += size; return file.toString('utf8', this.at - size, this.at); },
});

const sections = [];
for (let at = 8; at < file.length;) {
  const id = file[at], [size, start] = leb(at + 1), end = start + size, read = reader(start);
  sections.push({ id, start, end, name: id ? '' : read.text(), body: id ? start : read.at });
  at = end;
}
const section = key => sections.find(({ id, name }) => typeof key === 'number' ? id === key : name === key) ?? fail(`section ${key} is missing`);

const lists = new Set(['swift5_protocol_conformances', 'swift5_type_metadata', 'swift5_protocols']);
const functions = [], segments = [], symbols = [], names = [];
let imported = 0;
{
  const read = reader(section(2).body);
  for (let left = read.number(); left; left--) {
    read.text();
    read.text();
    if (read.byte() !== 0) fail('only functions may be imported');
    read.number();
    imported++;
  }
}
{
  const read = reader(section(10).body);
  for (let left = read.number(); left; left--) {
    const size = read.number();
    functions.push({ start: read.at, end: read.at + size, edges: [], known: false });
    read.at += size;
  }
}
{
  const read = reader(section(11).body);
  for (let left = read.number(); left; left--) {
    if (read.number() !== 0 || read.byte() !== 0x41) fail('only active data segments are supported');
    const address = read.number();
    read.byte();
    const size = read.number();
    segments.push({ address, start: read.at, end: read.at + size, items: [], relocations: [] });
    read.at += size;
  }
}
{
  const { body, end } = section('linking'), read = reader(body);
  if (read.number() !== 2) fail('unknown linking version');
  while (read.at < end) {
    const kind = read.byte(), size = read.number(), stop = read.at + size;
    if (kind === 5) for (let index = 0, count = read.number(); index < count; index++) {
      segments[index].name = read.text();
      read.number();
      read.number();
    }
    if (kind === 8) for (let left = read.number(); left; left--) {
      const symbol = { kind: read.byte(), flags: read.number(), name: '' }, missing = symbol.flags & 0x10;
      if (symbol.kind === 1) {
        symbol.name = read.text();
        if (!missing) [symbol.segment, symbol.offset, symbol.size] = [read.number(), read.number(), read.number()];
      } else {
        symbol.index = read.number();
        if (symbol.kind !== 3 && (!missing || symbol.flags & 0x40)) symbol.name = read.text();
      }
      symbols.push(symbol);
    }
    read.at = stop;
  }
}

for (const symbol of symbols) {
  if (symbol.kind === 0 && symbol.index >= imported) {
    const item = functions[symbol.index - imported];
    [item.known, item.name] = [true, item.name ?? symbol.name];
  }
  if (symbol.kind === 1 && symbol.segment !== undefined && !(symbol.flags & 0x200)) segments[symbol.segment].items.push(symbol);
}
for (const segment of segments) {
  const atoms = [], size = segment.end - segment.start;
  const sorted = segment.items.filter(item => item.size).sort((a, b) => a.offset - b.offset || b.size - a.size);
  let at = 0;
  const gap = until => { if (until > at) atoms.push({ segment, from: at, to: until, edges: [], loose: true }); };
  for (const { offset, size, name } of sorted) {
    if (offset < at) continue;
    gap(offset);
    at = offset + size;
    atoms.push({ segment, from: offset, to: at, edges: [], name });
  }
  gap(size);
  segment.starts = new Set(segment.items.map(({ offset }) => offset));
  segment.atoms = lists.has(segment.name) ? Array.from({ length: size / 4 }, (_, at) => ({ segment, from: at * 4, to: at * 4 + 4, edges: [] })) : atoms;
}
const search = (list, value, key) => {
  let low = 0, high = list.length - 1;
  while (low <= high) {
    const middle = (low + high) >> 1;
    if (list[middle][key] <= value) low = middle + 1;
    else high = middle - 1;
  }
  return list[high];
};
const atom = (segment, offset) => search(segment.atoms, Math.max(0, Math.min(offset, segment.end - segment.start - 1)), 'from');
const target = symbol => symbol.kind === 0 ? functions[symbol.index - imported]
  : symbol.kind === 1 && symbol.segment !== undefined && !(symbol.flags & 0x200) ? atom(segments[symbol.segment], symbol.offset) : undefined;

const addends = new Set([3, 4, 5, 8, 9, 11, 14, 15, 16, 17, 21, 22, 23, 25]), ends = new Map();
const relocations = (name, visit) => {
  const read = reader(section(name).body), base = sections[read.number()].start;
  for (let left = read.number(); left; left--) {
    const kind = read.byte(), offset = base + read.number(), index = read.number();
    if (addends.has(kind)) read.number();
    if (kind !== 6) visit(kind, offset, symbols[index]);
  }
};
relocations('reloc.CODE', (kind, offset, symbol) => {
  const owner = search(functions, offset, 'start'), goal = target(symbol);
  if (goal) owner.edges.push(goal);
  if (symbol.kind === 1 && /^__stop_/.test(symbol.name)) (ends.get(symbol.name) ?? ends.set(symbol.name, []).get(symbol.name)).push({ kind, offset });
});
const marked = new Set(), placed = segments.filter(({ start, end }) => end > start).sort((a, b) => a.address - b.address);
relocations('reloc.DATA', (kind, offset, symbol) => {
  const segment = search(segments, offset, 'start'), owner = atom(segment, offset - segment.start), goal = target(symbol);
  if (/^__stop_/.test(symbol.name)) fail(`data points at ${symbol.name}`);
  if (!goal) return;
  owner.edges.push(goal);
  marked.add(offset);
});
const locate = address => {
  const segment = search(placed, address, 'address');
  return segment && address < segment.address + segment.end - segment.start ? { segment, offset: address - segment.address, item: atom(segment, address - segment.address) } : undefined;
};
const word = address => {
  const { segment, offset } = locate(address) ?? fail(`nothing is stored at ${address}`);
  return file.readInt32LE(segment.start + offset);
};
const follow = address => {
  const goal = address + word(address);
  return goal % 2 ? word(goal - 1) : goal;
};
const absolute = /_swift_stdlib_|^\.L(metadata|got|switch\.table)|^\$s.*(Mf|WV|WP|Wp|N|Tv\d*_)$/;
const conformance = start => {
  const flags = file.readUInt32LE(start + 12), found = [0, 4, 8];
  let at = 16;
  if (flags >> 6 & 1) found.push(at), at += 4;
  for (let left = flags >> 8 & 255; left; left--, at += 12) found.push(at + 4, at + 8);
  if (flags >>> 24) at += 4 + (flags >>> 24) * 8;
  if (flags >> 16 & 1) {
    const count = file.readUInt32LE(start + at);
    for (let left = 0; left < count; left++) found.push(at + 4 + left * 8, at + 8 + left * 8);
    at += 4 + count * 8;
  }
  if (flags >> 17 & 1) found.push(at + 4, at + 8), at += 12;
  if (flags >> 19 & 1) found.push(at, at + 4);
  return found;
};
const nominal = start => {
  const flags = file.readUInt32LE(start), base = (flags & 31) === 16 ? 44 : 28, plain = base === 44 ? [0, 24, 28, 32, 36, 40] : [0, 20, 24];
  if (!(flags >> 7 & 1)) return plain;
  const parameters = file.readUInt16LE(start + base + 8), requirements = file.readUInt16LE(start + base + 10);
  let at = base + 16 + Math.ceil(parameters / 4) * 4;
  for (let offset = base + 8; offset < at; offset += 4) plain.push(offset);
  for (let left = requirements; left; left--, at += 12) plain.push(at);
  return plain;
};
const protocol = start => {
  const plain = [0, 12, 16];
  let at = 24;
  for (let left = file.readUInt32LE(start + 12); left; left--, at += 12) plain.push(at);
  for (let left = file.readUInt32LE(start + 16); left; left--, at += 8) plain.push(at);
  return plain;
};
const holds = (name, start) => {
  if (/^\$s.*Mc$/.test(name)) return new Set(conformance(start));
  const plain = /^\$s.*Mn$/.test(name) ? nominal(start) : /^\$s.*Mp$/.test(name) ? protocol(start) : [];
  return { has: offset => !plain.includes(offset) };
};
for (const segment of segments) {
  if (segment.name === '.bss' || lists.has(segment.name)) continue;
  const step = segment.name === 'swift5_typeref' ? 1 : 4;
  for (const owner of segment.atoms) {
    if (absolute.test(owner.name)) continue;
    const first = segment.start + owner.from, fields = holds(owner.name, first);
    for (let at = step === 1 ? first : Math.ceil((segment.address + owner.from) / 4) * 4 - segment.address + segment.start; at + 4 <= segment.start + owner.to; at += step) {
      if (marked.has(at) || !fields.has(at - first) || step === 1 && !(file[at - 1] > 0 && file[at - 1] < 0x18)) continue;
      const here = segment.address + at - segment.start, value = file.readInt32LE(at), found = value && locate(here + value - ((here + value) & 1));
      if (found && found.segment === segment && found.item !== owner && (found.item.loose || found.segment.starts.has(found.offset))) owner.edges.push(found.item);
    }
  }
}
const passive = new Set(['swift5_fieldmd', 'swift5_assocty', 'swift5_builtin', 'swift5_capture', 'swift5_reflstr', 'swift5_typeref', 'swift5_mpenum']);
for (const line of readFileSync(list, 'utf8').split('\n').filter(Boolean)) {
  const [name, answer] = line.split(' ');
  const found = symbols.find(symbol => symbol.kind === 0 && symbol.name === name && symbol.index >= imported) ?? fail(`${name} is not in the module, update ${list}`);
  target(found).cut = answer ?? 'trap';
}
const only = part => {
  const found = functions.filter(({ name }) => name?.startsWith(part));
  return found.length === 1 ? found[0] : fail(`${found.length} functions are named ${part}`);
};
const namer = only('_ZL30descriptorFromStandardMangling'), reflector = only('_ZN12_GLOBAL__N_110getFieldAtE'), standard = [], described = [];
namer.edges = namer.edges.filter(item => {
  const short = item.name?.match(/^\$s(Sc?[A-Za-z])M[pn]$/)?.[1];
  if (short) standard.push({ item, short });
  return !short;
});
const isProtocol = item => /^\$s.*Mp$/.test(item.name), isConformance = item => /^\$s.*Mc$/.test(item.name);
for (const segment of segments) for (const item of segment.atoms) {
  if (!isConformance(item)) continue;
  const here = segment.address + item.from, goal = locate((here + word(here)) & ~1)?.item;
  if (item.edges.filter(edge => edge === goal).length === 1) item.about = goal;
}
const ask = item => {
  if (item.asked || !isProtocol(item) && !/^\.Lgot\..*Mp$/.test(item.name)) return;
  item.asked = true;
  if (!isProtocol(item)) item.edges.forEach(ask);
};
const queue = [], mark = item => {
  if (!item || item.live) return;
  item.live = true;
  queue.push(item);
};
const spread = () => { while (queue.length) {
  const item = queue.pop();
  if (item.cut) continue;
  for (const goal of item.edges) {
    if (item.segment && goal.segment?.name === 'swift5_fieldmd') described.push(goal);
    else if (!item.segment || goal.segment?.name !== 'swift5_capture') mark(goal);
    if (!isProtocol(item) && item.segment?.name !== 'swift5_protocols' && !(isConformance(item) && goal === item.about)) ask(goal);
  }
}  };
const call = item => {
  let at = item.start, locals;
  [locals, at] = leb(at);
  if (locals) return;
  while (file[at] === 0x10) {
    let index;
    [index, at] = leb(at + 1);
    if (index >= imported) mark(functions[index - imported]);
    while (file[at] === 0x1a) at++;
  }
};
const read = reader(section(7).body);
for (let left = read.number(); left; left--) {
  read.text();
  const kind = read.byte(), index = read.number();
  if (kind === 0 && index >= imported) mark(functions[index - imported]);
}
for (const item of functions) {
  if (!item.known || !item.edges.length) call(item);
  if (!item.known) mark(item);
}
const records = [];
for (const segment of segments) {
  for (const item of segment.atoms) {
    if (lists.has(segment.name)) records.push(item);
    else if (item.loose && !passive.has(segment.name)) mark(item);
  }
}
spread();
const mangled = (at, end) => {
  let text = '';
  while (at < end) {
    const byte = file[at++];
    if (byte > 0 && byte < 0x18) at += 4;
    else if (byte > 0x30 && byte < 0x3a) {
      let size = byte - 0x30;
      while (file[at] >= 0x30 && file[at] < 0x3a) size = size * 10 + file[at++] - 0x30;
      at += size;
      text += ' ';
    } else text += String.fromCharCode(byte);
  }
  return text;
};
const typeref = segments.find(({ name }) => name === 'swift5_typeref');
for (let grown = true; grown;) {
  grown = false;
  if (reflector.live) {
    grown = described.some(item => !item.live);
    described.splice(0).forEach(mark);
  }
  if (namer.live) {
    const text = typeref.atoms.filter(item => item.live).map(({ from, to }) => mangled(typeref.start + from, typeref.start + to)).join(' ');
    for (const { item, short } of standard) {
      if (item.live || !text.includes(short)) continue;
      mark(item);
      ask(item);
      grown = true;
    }
  }
  spread();
  for (const record of records) {
    if (record.live) continue;
    const here = record.segment.address + record.from, goal = here + (word(here) & ~3), item = locate(goal)?.item ?? fail(`a record of ${record.segment.name} points nowhere`);
    let ready = item.live;
    if (record.segment.name === 'swift5_protocol_conformances') {
      const kind = word(goal + 12) >> 3 & 7, type = goal + 4 + word(goal + 4);
      if (kind > 1) fail(`a conformance of an unknown kind ${kind}`);
      const about = locate(follow(goal))?.item;
      ready = about?.live && (about.asked || !isProtocol(about)) && locate(kind ? word(type) : type)?.item.live;
    }
    if (!ready) continue;
    mark(record);
    spread();
    grown = true;
  }
}

for (const { name, live, edges } of functions) {
  const cut = live && /^\$s\d+Loom/.test(name) && edges.find(item => item.cut === 'trap');
  if (cut) fail(`${name} calls ${cut.name}, which is cut`);
}

const memory = Buffer.from(file), total = { code: 0, kept: 0, data: 0, held: 0 };
for (const segment of segments) {
  for (const item of segment.atoms) {
    const size = item.to - item.from;
    total.data += size;
    if (item.live) total.held += size;
    else memory.fill(0, segment.start + item.from, segment.start + item.to);
  }
}
const sums = segments.find(({ name }) => name === '.swift_modhash');
if (sums) {
  const read = [...functions, ...segments.flatMap(({ atoms }) => atoms)].some(item => item.edges.some(({ segment }) => segment === sums));
  if (read) fail('the checksums of the modules are read by the program');
  memory.fill(0, sums.start, sums.end);
}
for (const segment of segments) {
  if (!lists.has(segment.name)) continue;
  const live = segment.atoms.filter(item => item.live), size = segment.end - segment.start;
  memory.fill(0, segment.start, segment.end);
  live.forEach(({ from }, at) => memory.writeInt32LE(file.readInt32LE(segment.start + from) + from - at * 4, segment.start + at * 4));
  const places = ends.get(`__stop_${segment.name}`) ?? fail(`nobody reads the end of ${segment.name}`);
  for (const { kind, offset } of places) {
    if (kind !== 4 && kind !== 11) fail(`the end of ${segment.name} is read in an unknown way`);
    let value = 0;
    for (let byte = 0; byte < 5; byte++) value |= (file[offset + byte] & 127) << 7 * byte;
    if (value !== segment.address + size) fail(`the end of ${segment.name} is not where expected`);
    value = segment.address + live.length * 4;
    for (let byte = 0; byte < 5; byte++) memory[offset + byte] = value >> 7 * byte & 127 | (byte < 4 ? 128 : 0);
  }
  console.log(`${segment.name}: ${live.length} of ${segment.atoms.length} records stay`);
}
const nothing = Buffer.from([3, 0, 0, 11]), none = Buffer.from([4, 0, 0x41, 0, 11]), bodies = functions.map(item => {
  const size = item.end - item.start;
  total.code += size;
  if (item.live && item.cut === 'nil') return none;
  if (!item.live || item.cut) return nothing;
  total.kept += size;
  return Buffer.concat([uleb(size), memory.subarray(item.start, item.end)]);
});
const parts = [file.subarray(0, 8)];
for (const { id, start, end, name } of sections) {
  if (!id && name !== 'name' && name !== 'target_features') continue;
  const body = id === 10 ? Buffer.concat([uleb(functions.length), ...bodies]) : memory.subarray(start, end);
  parts.push(Buffer.from([id]), uleb(body.length), body);
}
writeFileSync(to, Buffer.concat(parts));
if (report) writeFileSync(report, JSON.stringify(functions.map(item => [item.name, item.end - item.start, Boolean(item.live)])));
const mb = size => (size / 1048576).toFixed(2);
console.log(`VERDICT ok: code ${mb(total.code)} -> ${mb(total.kept)} MB, data ${mb(total.data)} -> ${mb(total.held)} MB`);
