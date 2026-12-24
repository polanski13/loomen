const letters = new Intl.Segmenter(undefined, { granularity: 'grapheme' });
const half = (text, at) => at > 0 && at < text.length && text.charCodeAt(at - 1) >> 10 === 0x36 && text.charCodeAt(at) >> 10 === 0x37;

export const typing = () => {
  let known = '', fixed = 0;
  return {
    clear() { [known, fixed] = ['', 0]; },
    settle() { fixed = known.length; },
    take(now, caret = now.length) {
      const tail = now.slice(caret), rest = tail && known.endsWith(tail) ? tail.length : 0;
      const most = Math.min(known.length, now.length) - rest;
      let same = 0;
      while (same < most && known[same] === now[same]) same++;
      if (half(known, same) || half(now, same)) same--;
      let back = 0;
      if (!rest && same >= fixed && same < known.length) {
        let start = 0;
        for (const { index } of letters.segment(known)) {
          if (index <= same) [start, back] = [index, 1]; else back++;
        }
        same = start;
      }
      const text = now.slice(same, now.length - rest);
      known = now;
      if (rest || fixed > now.length) fixed = now.length;
      return { back, text };
    },
  };
};
