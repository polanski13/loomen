const fresh = () => new OffscreenCanvas(1, 1).getContext('2d');

export class Layers {
  pool = [];
  open = [];

  sheet(parent, [left, top, right, bottom]) {
    const made = this.pool[this.open.length] ??= fresh(), { width, height } = parent.canvas;
    if (made.canvas.width < width || made.canvas.height < height) [made.canvas.width, made.canvas.height] = [Math.max(width, made.canvas.width), Math.max(height, made.canvas.height)];
    made.setTransform(1, 0, 0, 1, 0, 0);
    made.globalCompositeOperation = 'source-over';
    made.clearRect(left, top, right - left, bottom - top);
    made.setTransform(parent.getTransform());
    return made;
  }

  step(kind, context, box) {
    if (kind === 0) {
      const { a, e, f } = context.getTransform(), { width, height } = context.canvas;
      const place = [Math.max(0, Math.floor(box[0] * a + e)), Math.max(0, Math.floor(box[1] * a + f)), Math.min(width, Math.ceil(box[2] * a + e)), Math.min(height, Math.ceil(box[3] * a + f))];
      const layer = this.sheet(context, place);
      this.open.push({ parent: context, layer, place, masked: false });
      return layer;
    }
    if (kind === 1) {
      const { parent, layer, place } = this.open.at(-1), mask = this.sheet(parent, place);
      this.open.push({ parent: layer, layer: mask, place, masked: true });
      return mask;
    }
    const { parent, layer, place } = this.open.pop();
    this.lay(parent, layer, place, 'destination-in');
    return this.drop();
  }

  drop() {
    const { parent, layer, place, masked } = this.open.pop();
    if (!masked) this.lay(parent, layer, place, 'source-over');
    return parent;
  }

  lay(parent, layer, [left, top, right, bottom], how) {
    if (!(right > left && bottom > top)) return;
    parent.save();
    parent.setTransform(1, 0, 0, 1, 0, 0);
    parent.beginPath();
    parent.rect(left, top, right - left, bottom - top);
    parent.clip();
    parent.globalCompositeOperation = how;
    parent.drawImage(layer.canvas, left, top, right - left, bottom - top, left, top, right - left, bottom - top);
    parent.restore();
  }
}
