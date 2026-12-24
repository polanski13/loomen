const steps = '9,9,10,11,12,12,13,14,14,15,16,17,17,18,19,19,20,21,21,22,23,23,23,24,24,24,24,25,25,25,26,26,26,26,27,27,27,28,28,29,30,30,31,31,32,32,33,33,34,35,35,36,36,37,37,38,38,39,40,40,41,41,42,42,43,43,44,44,45,45,46,46,47,47,48,48,49,49,50,50,50,51,51,52,52'.split(',').map(Number);
const slope = (x, ...points) => {
  const at = Math.max(1, points.findIndex(([edge]) => x <= edge)), [[from, low], [to, high]] = [points[at - 1], points[at]];
  return low + (x - from) * (high - low) / (to - from);
};

export const pictured = /\p{Emoji_Presentation}|\ufe0f|\u20e3/u;
export const advance = size => size < 6 ? size * 1.5 : size > 48 ? size + 4 : steps[Math.round((size - 6) * 2)];
export const drawn = size => ({
  size: size <= 16 ? size * 1.25 : size < 24 ? 20 + (size - 16) / 2 : size,
  left: size <= 16 ? size * 0.063 + 0.13 : slope(size, [16, 1.14], [24, 1.3], [34, 1.77], [40, 2], [1000, 2]),
  down: size <= 16 ? size / 4 : size < 24 ? 4 - (size - 16) / 8 : size / 8,
});
