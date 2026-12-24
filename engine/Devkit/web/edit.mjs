const plain = value => value !== null && typeof value === 'object' && !Array.isArray(value);

const list = (old, now) => {
  const places = new Map(old.map((item, at) => [item, at])), pieces = [];
  for (const item of now) {
    const at = places.get(item), last = pieces.at(-1);
    if (at === undefined) pieces.push([item]);
    else if (last?.length === 2 && last[0] + last[1] === at) last[1]++;
    else pieces.push([at, 1]);
  }
  return [3, pieces];
};

export const edit = (old, now) => {
  if (old === now) return [0];
  if (Array.isArray(old) && Array.isArray(now)) return list(old, now);
  if (!plain(old) || !plain(now)) return [1, now];
  const changed = {}, gone = Object.keys(old).filter(key => old[key] !== undefined && now[key] === undefined);
  for (const [key, value] of Object.entries(now)) {
    if (value === undefined || value === old[key]) continue;
    changed[key] = old[key] === undefined ? [1, value] : edit(old[key], value);
  }
  return [2, changed, gone];
};
