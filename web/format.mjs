const cache = new Map();

const kept = (kind, tag, options) => {
  const key = kind + tag + JSON.stringify(options);
  let made = cache.get(key);
  if (!made) {
    if (cache.size > 400) cache.clear();
    cache.set(key, made = new Intl[kind](tag, options));
  }
  return made;
};

const keywords = { calendar: 'ca', numbers: 'nu', hours: 'hc', currency: 'cu', measure: 'ms', collation: 'co' };

export const localeTag = id => {
  const [name, extra = ''] = id.split('@');
  const base = name.split('.')[0].replaceAll('_', '-').replace(/-POSIX$/i, '');
  const kept = extra.split(';').map(pair => pair.split('=')).filter(([key, value]) => keywords[key] && value).map(([key, value]) => `${keywords[key]}-${value.toLowerCase()}`);
  for (const tag of [base + (kept.length ? '-u-' + kept.join('-') : ''), base, base.split('-')[0]]) {
    try {
      return Intl.getCanonicalLocales(tag)[0] ?? 'en-US';
    } catch {}
  }
  return 'en-US';
};

const isPosix = id => /POSIX/i.test(id);
const options = detail => Object.fromEntries(detail.split(';').map(pair => pair.split(/=(.*)/s)));
const pad = (number, width) => (number < 0 ? '-' : '') + String(Math.abs(number)).padStart(width, '0');
const native = (tag, text) => {
  const digits = [...kept('NumberFormat', tag, { useGrouping: false }).format(9876543210)].reverse();
  return digits[0] === '0' || digits.length !== 10 ? text : text.replace(/\d/g, digit => digits[digit]);
};

const offsets = new Map();

export const zoneOffset = (zone, seconds) => {
  const fixed = /^GMT([+-])(\d\d)(\d\d)$/.exec(zone);
  if (fixed) return (fixed[1] === '-' ? -1 : 1) * (fixed[2] * 3600 + fixed[3] * 60);
  if (zone === 'GMT' || zone === 'UTC') return 0;
  const hour = Math.floor(seconds / 900), key = zone + hour;
  let offset = offsets.get(key);
  if (offset === undefined) {
    try {
      const field = {};
      const at = hour * 900;
      for (const part of kept('DateTimeFormat', 'en-US', { timeZone: zone, calendar: 'gregory', hourCycle: 'h23', era: 'short', year: 'numeric', month: 'numeric', day: 'numeric', hour: 'numeric', minute: 'numeric', second: 'numeric' }).formatToParts(at * 1000)) field[part.type] = part.value;
      const local = new Date(0);
      local.setUTCFullYear(field.era === 'BC' ? 1 - field.year : +field.year, field.month - 1, +field.day);
      local.setUTCHours(+field.hour, +field.minute, +field.second);
      offset = local / 1000 - at;
    } catch {
      return NaN;
    }
    if (offsets.size > 4000) offsets.clear();
    offsets.set(key, offset);
  }
  return offset;
};

const jsZone = zone => /^GMT[+-]\d{4}$/.test(zone) ? zone.slice(3, 6) + ':' + zone.slice(6) : zone === 'GMT' ? 'UTC' : zone;
const part = (tag, settings, value, type) => kept('DateTimeFormat', tag, settings).formatToParts(value).find(piece => piece.type === type)?.value ?? '';
const widths = { 1: 'short', 2: 'short', 3: 'short', 4: 'long', 5: 'narrow', 6: 'short' };

const isoWeek = (year, day, weekday, first, minimum) => {
  const start = ((weekday - day) % 7 + 14 - first) % 7;
  return Math.floor((day + start) / 7) + (7 - start >= minimum ? 1 : 0);
};

const offsetText = (seconds, letter, count) => {
  if (letter === 'X' && !seconds) return 'Z';
  const sign = seconds < 0 ? '-' : '+', total = Math.abs(seconds), hours = Math.floor(total / 3600), minutes = Math.floor(total / 60) % 60;
  if (letter === 'O') return seconds || count === 4 ? `GMT${sign}${count === 4 ? pad(hours, 2) : hours}${minutes || count === 4 ? ':' + pad(minutes, 2) : ''}` : 'GMT';
  if (count === 1) return sign + pad(hours, 2) + (minutes ? pad(minutes, 2) : '');
  return sign + pad(hours, 2) + (count % 2 ? ':' : '') + pad(minutes, 2);
};

const fieldText = (letter, count, at) => {
  const { tag, posix, moment, local, offset, zone } = at;
  const year = local.getUTCFullYear(), month = local.getUTCMonth(), day = local.getUTCDate(), hour = local.getUTCHours(), weekday = local.getUTCDay();
  const text = (settings, type) => part(tag, { timeZone: 'UTC', calendar: 'gregory', ...settings }, local, type);
  const zoneName = style => part(tag, { timeZone: jsZone(zone), timeZoneName: style }, moment, 'timeZoneName');
  switch (letter) {
    case 'G': return text({ era: count === 5 ? 'narrow' : count === 4 ? 'long' : 'short', year: 'numeric' }, 'era');
    case 'y': case 'u': case 'Y': {
      const shown = letter === 'y' && year <= 0 ? 1 - year : year;
      return count === 2 ? pad(shown % 100, 2) : pad(shown, count);
    }
    case 'M': return count < 3 ? pad(month + 1, count) : text({ month: widths[count], day: 'numeric' }, 'month');
    case 'L': return count < 3 ? pad(month + 1, count) : text({ month: widths[count] }, 'month');
    case 'Q': case 'q': return count < 3 ? pad(Math.floor(month / 3) + 1, count) : 'Q' + (Math.floor(month / 3) + 1);
    case 'd': return pad(day, count);
    case 'D': return pad(Math.floor((Date.UTC(2000, month, day) - Date.UTC(2000, 0, 1)) / 864e5) + (month > 1 && !(year % 4 === 0 && (year % 100 || year % 400 === 0)) ? 0 : 1), count);
    case 'E': return text({ weekday: widths[count] }, 'weekday');
    case 'c': case 'e': return count < 3 ? pad((weekday - firstDay(tag) + 7) % 7 + 1, count) : text({ weekday: widths[count] }, 'weekday');
    case 'W': return pad(isoWeek(year, day, weekday, 0, 1), count);
    case 'a': case 'b': return posix ? (hour < 12 ? 'AM' : 'PM') : dayPeriod(tag, local);
    case 'B': return text({ hour: 'numeric', dayPeriod: widths[count], hour12: true }, 'dayPeriod');
    case 'h': return pad(hour % 12 || 12, count);
    case 'H': return pad(hour, count);
    case 'K': return pad(hour % 12, count);
    case 'k': return pad(hour || 24, count);
    case 'm': return pad(local.getUTCMinutes(), count);
    case 's': return pad(local.getUTCSeconds(), count);
    case 'S': return pad(local.getUTCMilliseconds(), 3).padEnd(count, '0').slice(0, count);
    case 'A': return pad(local - Date.UTC(year, month, day), count);
    case 'z': return zoneName(count === 4 ? 'long' : 'short');
    case 'v': return zoneName(count === 4 ? 'longGeneric' : 'shortGeneric');
    case 'V': return zone;
    case 'Z': return count === 4 ? offsetText(offset, 'O', 4) : count === 5 ? offsetText(offset, 'X', 3) : offsetText(offset, 'x', 2);
    case 'O': case 'x': case 'X': return offsetText(offset, letter, count);
    default: return '';
  }
};

const fieldValue = (letter, count, at) => {
  const text = fieldText(letter, count, at);
  return /\d/.test(text) && !/[zZOxXvV]/.test(letter) ? native(at.tag, text) : text;
};

const firstDay = tag => {
  const locale = new Intl.Locale(tag);
  return ((locale.getWeekInfo?.() ?? locale.weekInfo)?.firstDay ?? 7) % 7;
};

const dayPeriod = (tag, local) => part(tag, { timeZone: 'UTC', hour: 'numeric', hourCycle: 'h12' }, local, 'dayPeriod');

export const formatPattern = (pattern, id, zone, seconds) => {
  const offset = zoneOffset(zone, seconds), moment = new Date(Math.floor(seconds * 1000));
  const at = { tag: localeTag(id), posix: isPosix(id), moment, local: new Date(+moment + offset * 1000), offset, zone };
  let output = '';
  for (const [whole, quoted, letters] of pattern.matchAll(/'((?:[^']|'')*)'|([A-Za-z])\2*|[^A-Za-z']+/g)) {
    output += letters ? fieldValue(letters, whole.length, at) : quoted === undefined ? whole : quoted === '' ? "'" : quoted.replaceAll("''", "'");
  }
  return output;
};

const letters = {
  year: value => value.length === 2 ? 'yy' : 'y', relatedYear: () => 'y', day: value => 'd'.repeat(value.length), minute: () => 'mm', second: () => 'ss', dayPeriod: () => 'a',
};

export const templatePattern = (template, id) => {
  const tag = localeTag(id), count = expression => template.match(expression)?.[0].length ?? 0;
  const settings = { timeZone: 'UTC', calendar: 'gregory' };
  const years = count(/[yYu]+/), months = count(/[ML]+/), days = count(/d+/), weekdays = count(/[Eec]+/), hours = count(/[jJhHkKC]+/);
  if (count(/G+/)) settings.era = 'short';
  if (years) settings.year = years === 2 ? '2-digit' : 'numeric';
  if (months) settings.month = ['', 'numeric', '2-digit', 'short', 'long', 'narrow'][months];
  if (weekdays) settings.weekday = widths[weekdays];
  if (days) settings.day = days === 2 ? '2-digit' : 'numeric';
  if (hours) settings.hour = hours === 2 ? '2-digit' : 'numeric';
  if (count(/m+/)) settings.minute = '2-digit';
  if (count(/s+/)) settings.second = '2-digit';
  if (/[hK]/.test(template)) settings.hourCycle = 'h12';
  if (/[Hk]/.test(template)) settings.hourCycle = 'h23';
  if (Object.keys(settings).length < 3) return null;
  const format = kept('DateTimeFormat', tag, settings), clock = { h11: 'K', h12: 'h', h23: 'H', h24: 'k' }[format.resolvedOptions().hourCycle];
  const sample = new Date(Date.UTC(2026, 8, 6, 3, 4, 5));
  const alone = settings.month && part(tag, { timeZone: 'UTC', calendar: 'gregory', month: settings.month }, sample, 'month');
  const wide = part(tag, { timeZone: 'UTC', timeStyle: 'short' }, sample, 'hour').length === 2;
  let output = '';
  const parts = format.formatToParts(sample), split = parts.findIndex(piece => piece.type === 'hour');
  for (const [index, { type, value }] of parts.entries()) {
    const standalone = value === alone && (value !== part(tag, { timeZone: 'UTC', calendar: 'gregory', month: settings.month, day: 'numeric' }, sample, 'month') || !(days || years));
    if (type === 'month') output += /^\p{Nd}+$/u.test(value) ? 'M'.repeat(value.length) : (standalone && !/^\p{Nd}/u.test(value) ? 'L' : 'M').repeat(months);
    else if (type === 'weekday') output += (days ? 'E' : 'c').repeat(weekdays < 3 ? 3 : weekdays);
    else if (type === 'hour') output += clock.repeat(/^\p{Nd}{2}$/u.test(value) || (clock === 'H' && settings.minute && wide) ? 2 : 1);
    else if (type === 'era') output += 'G';
    else if (type === 'year' && /Y/.test(template)) output += 'Y'.repeat(value.length === 2 ? 2 : 1);
    else if (letters[type]) output += letters[type](value);
    else {
      const literal = months > 2 && index === split - 1 && (days || years) ? between(tag, 'medium') : parts[index + 1]?.type === 'dayPeriod' && tag.startsWith('en') ? '\u202f' : value;
      output += literal.replace(/[A-Za-z]+(?:[^\p{Nd}]*[A-Za-z]+)*/gu, text => `'${text.replaceAll("'", "''")}'`);
    }
  }
  return /^(ru|uk|fr)/.test(tag) ? output.replace(/(?<=y) (?=[гр]\.)| (?=a)/g, '\u202f') : output;
};

const narrow = (tag, text) => {
  if (tag.startsWith('en')) return text.replace(/ (?=[AaPp][Mm]\b)/g, '\u202f');
  if (tag.startsWith('ru')) return text.replace(/(?<=\d) (?=г\.)/g, '\u202f');
  if (tag.startsWith('uk')) return text.replace(/(?<=\d) (?=р\.)/g, '\u202f');
  if (tag.startsWith('ar')) return text.replace(/ (?=[صم]$)/g, '\u00a0');
  return text;
};

const styled = (detail, id, zone, seconds) => {
  const { date, time, relative, gregorian } = options(detail), tag = localeTag(id), base = { timeZone: jsZone(zone), ...(gregorian ? { calendar: 'gregory' } : {}) };
  const moment = new Date(seconds * 1000), piece = settings => narrow(tag, kept('DateTimeFormat', tag, { ...base, ...settings }).format(moment));
  if (date === 'none') return time === 'none' ? '' : piece({ timeStyle: time });
  const day = at => Math.floor((at + zoneOffset(zone, at)) / 86400), distance = relative ? day(seconds) - day(Date.now() / 1000) : 9;
  let shown = Math.abs(distance) <= 1 ? kept('RelativeTimeFormat', tag, { numeric: 'auto' }).format(distance, 'day') : piece({ dateStyle: date });
  if (Math.abs(distance) <= 1) shown = shown[0].toLocaleUpperCase(tag) + shown.slice(1);
  return time === 'none' ? shown : shown + between(tag, date) + piece({ timeStyle: time });
};

const between = (tag, style) => {
  if (tag.startsWith('en')) return style === 'short' ? ', ' : ' at ';
  const settings = { timeZone: 'UTC', dateStyle: style, timeStyle: 'short' }, whole = kept('DateTimeFormat', tag, settings).format(0);
  const date = kept('DateTimeFormat', tag, { timeZone: 'UTC', dateStyle: style }).format(0), time = kept('DateTimeFormat', tag, { timeZone: 'UTC', timeStyle: 'short' }).format(0);
  return whole.startsWith(date) && whole.endsWith(time) ? whole.slice(date.length, -time.length) : ' ';
};

const numberText = (detail, id, value) => {
  const { style, currency, max, min, plain, group } = options(detail), settings = {};
  if (style === 'percent') settings.style = 'percent';
  if (style === 'currency') Object.assign(settings, { style, currency: currency ?? 'USD' });
  const fraction = max ?? (style === 'decimal' ? 3 : style === 'currency' ? undefined : 0);
  if (fraction !== undefined) settings.maximumFractionDigits = Math.min(+fraction, 100);
  if (min !== undefined) settings.minimumFractionDigits = +min;
  if (settings.minimumFractionDigits > settings.maximumFractionDigits) settings.maximumFractionDigits = settings.minimumFractionDigits;
  settings.useGrouping = plain || isPosix(id) ? false : 'auto';
  settings.roundingMode = 'halfEven';
  const format = kept('NumberFormat', localeTag(id), settings);
  return group === undefined ? format.format(value) : format.formatToParts(value).map(piece => piece.type === 'group' ? group : piece.value).join('');
};

const symbol = (id, type) => kept('NumberFormat', localeTag(id), { useGrouping: 'always' }).formatToParts(1234567.5).find(piece => piece.type === type)?.value ?? '';

const nameText = (id, kind, code) => {
  const tag = localeTag(id);
  if (kind === 'maximal') return new Intl.Locale(tag).maximize().toString();
  if (kind === 'regionOf') return new Intl.Locale(tag).region ?? '';
  const wanted = kind === 'language' ? localeTag(code) : code.toUpperCase().length === 4 ? code[0].toUpperCase() + code.slice(1).toLowerCase() : code.toUpperCase();
  return kept('DisplayNames', tag, { type: kind, fallback: 'none' }).of(wanted) ?? '';
};

const unitsText = (id, width, detail) => {
  const tag = localeTag(id);
  const shown = detail.split(';').map(pair => pair.split('=')).map(([unit, value]) => kept('NumberFormat', tag, { style: 'unit', unit, unitDisplay: width === 'wide' ? 'long' : width }).format(+value));
  return kept('ListFormat', tag, { type: 'unit', style: width === 'wide' ? 'long' : width }).format(shown);
};

const word = '[\\p{L}\\p{M}\\p{Nd}\\p{Pc}\\u200C\\u200D]';
const expressions = new Map();

const matches = (pattern, text) => {
  let expression = expressions.get(pattern);
  if (!expression) {
    const source = pattern.replace(/\\A/g, '^').replace(/\\z/g, '$').replace(/\\b/g, `(?:(?<=${word})(?!${word})|(?<!${word})(?=${word}))`);
    expressions.set(pattern, expression = new RegExp(source, 'gu'));
  }
  return [...text.matchAll(expression)].map(match => `${match.index} ${match[0].length}`).join(' ');
};

const answers = [
  () => Intl.NumberFormat().resolvedOptions().locale.replaceAll('-', '_'),
  () => Intl.DateTimeFormat().resolvedOptions().timeZone,
  (id, zone, detail, value) => detail.startsWith('pattern=') ? formatPattern(detail.slice(8), id, zone, value) : styled(detail, id, zone, value),
  (id, zone, detail) => templatePattern(detail, id),
  (id, zone, detail, value) => numberText(detail, id, value),
  (id, zone, detail) => symbol(id, detail),
  (id, kind, detail) => nameText(id, kind, detail),
  (id, zone, detail, value) => kept('RelativeTimeFormat', localeTag(id), { numeric: 'always' }).format(value, detail),
  (id, width, detail) => unitsText(id, width, detail),
  (id, pattern, text) => matches(pattern, text),
  (id, zone, detail) => (console.error(detail), ''),
  (left, right) => String(kept('Collator', 'en', { numeric: true }).compare(left, right)),
];

export const answer = (kind, [locale, zone, detail], value) => {
  try {
    return answers[kind](locale, zone, detail, value);
  } catch {
    return null;
  }
};
