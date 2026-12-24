export const compare = `globalThis.compare = () => {
  const { screen } = loomen, canvas = document.querySelector('canvas'), copy = new OffscreenCanvas(canvas.width, canvas.height), context = copy.getContext('2d', { willReadFrequently: true });
  const pixels = () => { context.clearRect(0, 0, copy.width, copy.height); context.drawImage(canvas, 0, 0); return context.getImageData(0, 0, copy.width, copy.height).data; };
  const still = performance.now();
  performance.now = () => still;
  screen.redraw();
  screen.refresh();
  const kept = pixels();
  screen.dress(document.documentElement.dataset.theme);
  screen.refresh();
  const fresh = pixels();
  delete performance.now;
  let points = 0, most = 0, place = null;
  for (let at = 0; at < kept.length; at += 4) {
    const far = Math.max(Math.abs(kept[at] - fresh[at]), Math.abs(kept[at + 1] - fresh[at + 1]), Math.abs(kept[at + 2] - fresh[at + 2]));
    if (far <= 16) continue;
    points++;
    place ??= [at / 4 % copy.width / 2, Math.floor(at / 4 / copy.width) / 2];
    most = Math.max(most, far);
  }
  return { points, most, place, blank: new Set(new Uint32Array(fresh.buffer)).size < 8 };
}`;
