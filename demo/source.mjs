const pattern = /("(?:\\.|[^"\\])*")|\b(state|let|func|component|if|else|for|in|key|on|withAnimation)\b|^(title)\b/gm;

export const paint = text => {
  const parts = [];
  let at = 0;
  for (const found of text.matchAll(pattern)) {
    parts.push(text.slice(at, found.index), Object.assign(document.createElement(found[1] ? 'i' : 'b'), { textContent: found[0] }));
    at = found.index + found[0].length;
  }
  return [...parts, text.slice(at)];
};
