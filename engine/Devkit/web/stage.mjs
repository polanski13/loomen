import { programs } from './glsl.mjs';

const corner = `#version 300 es
void main() { gl_Position = vec4(vec2(gl_VertexID & 1, gl_VertexID >> 1) * 4.0 - 1.0, 0.0, 1.0); }`;
const over = `#version 300 es
precision highp float;
uniform sampler2D layer;
uniform vec4 values[13];
out vec4 made;
void main() { made = texelFetch(layer, ivec2(gl_FragCoord.xy), 0) * values[0].x; }`;
const twice = text => text.replace('out vec4 made;', 'layout(location = 0) out vec4 made;\nlayout(location = 1) out vec4 again;').replace(/\}\s*$/, 'again = made; }');
const most = 40, patience = 90;

export class Stage {
  constructor() { Object.assign(this, { state: 'new', known: new Map(), listeners: new Set(), size: [0, 0], loose: 0, turn: 0 }); }

  tell() { for (const listener of this.listeners) listener(); }

  prepare() {
    this.canvas ??= this.make();
    const gl = this.gl = this.canvas?.getContext('webgl2', { antialias: false, depth: false, stencil: false, alpha: true });
    this.state = gl ? 'waiting' : 'none';
    if (!gl) return;
    const later = gl.getExtension('KHR_parallel_shader_compile'), head = this.shader(gl.VERTEX_SHADER, corner);
    gl.getExtension('EXT_color_buffer_half_float') ?? gl.getExtension('EXT_color_buffer_float');
    const made = Object.entries({ ...programs, over, base: twice(programs.base), blur: twice(programs.blur), down: twice(programs.down) }).map(([name, text]) => {
      const program = gl.createProgram();
      gl.attachShader(program, head);
      gl.attachShader(program, this.shader(gl.FRAGMENT_SHADER, text));
      gl.linkProgram(program);
      return [name, program];
    });
    const check = () => {
      if (this.state !== 'waiting') return;
      if (later && !made.every(([, program]) => gl.getProgramParameter(program, later.COMPLETION_STATUS_KHR))) return void setTimeout(check, 16);
      const broken = made.find(([, program]) => !gl.getProgramParameter(program, gl.LINK_STATUS));
      if (broken) console.error(`glass: ${broken[0]} ${gl.getProgramInfoLog(broken[1])}`);
      this.programs = Object.fromEntries(made.map(([name, program]) => [name, { program, scene: gl.getUniformLocation(program, 'scene'), values: gl.getUniformLocation(program, 'values') }]));
      this.state = broken ? 'none' : 'ready';
      this.turn++;
      gl.bindVertexArray(gl.createVertexArray());
      this.tell();
    };
    setTimeout(check, 0);
  }

  make() {
    if (!OffscreenCanvas.prototype.transferToImageBitmap) return null;
    const canvas = new OffscreenCanvas(1, 1);
    canvas.addEventListener('webglcontextlost', event => {
      event.preventDefault();
      this.state = 'lost';
      this.tell();
    });
    canvas.addEventListener('webglcontextrestored', () => {
      [this.state, this.known] = ['new', new Map()];
      this.tell();
    });
    return canvas;
  }

  get ready() {
    if (this.state === 'new') this.prepare();
    return this.state === 'ready';
  }

  shader(kind, text) {
    const { gl } = this, made = gl.createShader(kind);
    gl.shaderSource(made, text);
    gl.compileShader(made);
    return made;
  }

  blank(width, height, levels, half) {
    const { gl } = this, texture = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, texture);
    gl.texStorage2D(gl.TEXTURE_2D, levels, half ? gl.RGBA16F : gl.RGBA8, width, height);
    for (const [name, value] of [[gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_MIN_FILTER, levels > 1 ? gl.LINEAR_MIPMAP_LINEAR : gl.LINEAR]]) gl.texParameteri(gl.TEXTURE_2D, name, value);
    return { texture };
  }

  texture(role, width, height, levels = 1, half = false) {
    const { gl, known } = this, key = [role, width, height, levels, half].join();
    let made = known.get(key);
    if (made) known.delete(key);
    else {
      if (known.size >= most) {
        const [oldest, item] = known.entries().next().value;
        for (const { texture } of [item, ...item.steps]) gl.deleteTexture(texture);
        for (const frame of item.frames) gl.deleteFramebuffer(frame);
        known.delete(oldest);
      }
      made = { ...this.blank(width, height, levels, half), frames: [], steps: [] };
      for (let level = 0; level < levels; level++) {
        made.frames.push(gl.createFramebuffer());
        gl.bindFramebuffer(gl.FRAMEBUFFER, made.frames[level]);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, made.texture, level);
        if (level === levels - 1) continue;
        made.steps.push(this.blank(Math.max(1, width >> level), Math.max(1, height >> level), 1, half));
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT1, gl.TEXTURE_2D, made.steps[level].texture, 0);
        gl.drawBuffers([gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1]);
      }
    }
    known.set(key, made);
    return made;
  }

  pass(name, target, [width, height], source, { scene, values, level = 0, blend = false, clear = false }) {
    const { gl } = this, { program, scene: sceneAt, values: valuesAt } = this.programs[name];
    gl.bindFramebuffer(gl.FRAMEBUFFER, target.frames[level]);
    gl.viewport(0, 0, width, height);
    if (clear) {
      gl.clearColor(0, 0, 0, 0);
      gl.clear(gl.COLOR_BUFFER_BIT);
    } else if (!blend) gl.invalidateFramebuffer(gl.FRAMEBUFFER, target.steps[level] ? [gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1] : [gl.COLOR_ATTACHMENT0]);
    gl.useProgram(program);
    gl.bindTexture(gl.TEXTURE_2D, source.texture);
    if (scene) gl.uniform4fv(sceneAt, scene);
    if (values) {
      const padded = new Float32Array(52);
      padded.set(values);
      gl.uniform4fv(valuesAt, padded);
    }
    if (blend) {
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    } else gl.disable(gl.BLEND);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }

  pyramid(source, plan) {
    const { capOrigin, capSize, cpx, root, origin, base, stored, whole, mips, edge, shrinks, flips, bare, skips, half } = plan;
    const taken = this.texture('taken', ...capSize, 1, half);
    this.pass('capture', taken, capSize, source, { values: [...capOrigin, ...capSize, cpx, shrinks, ...root, flips, ...origin] });
    if (skips) return taken;
    const made = this.texture('pyramid', ...stored, mips), fetch = size => [...base, capSize[0] - 1, capSize[1] - 1, ...size, edge, flips, capSize[1]];
    let level = 0;
    if (!bare) this.pass('base', made, stored, taken, { values: fetch(stored), level: level++ });
    if (level < mips) {
      const size = whole.map(side => Math.max(1, side >> 1));
      this.pass('blur', made, size, taken, { values: fetch(size), level: level++ });
    }
    for (; level < mips; level++) {
      const size = stored.map(side => Math.max(1, side >> level));
      this.pass('down', made, size, made.steps[level - 1], { values: [...size, 1 / size[0], 1 / size[1], flips], level });
    }
    return made;
  }

  upload(texture, canvas, size) {
    const { gl } = this;
    gl.bindTexture(gl.TEXTURE_2D, texture.texture);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, ...size, gl.RGBA, gl.UNSIGNED_BYTE, canvas);
  }

  copy(from, [x, y], to, [width, height]) {
    const { gl } = this;
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, from.frames[0]);
    gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, to.frames[0]);
    gl.blitFramebuffer(x, y, x + width, y + height, 0, 0, width, height, gl.COLOR_BUFFER_BIT, gl.NEAREST);
  }

  steps(v, [now, next], origin, size) {
    const turn = (name, scene, values) => {
      this.pass(name, next, size, now, { scene, values });
      [now, next] = [next, now];
    };
    let at = 1;
    const take = length => v.subarray(at, at += length), placed = () => {
      const scene = take(332).slice();
      scene.set(origin, 134);
      return scene;
    };
    for (let step = 0; step < v[0]; step++) {
      if (take(1)[0] === 2) {
        turn('tint', placed(), take(36));
        continue;
      }
      const [opacity, cpx, ...sizes] = take(6), n = take(21);
      const plan = { cpx, capOrigin: n.subarray(0, 2), capSize: n.subarray(2, 4), root: n.subarray(4, 6), origin, base: n.subarray(8, 10), stored: [...n.subarray(10, 12)], whole: [...n.subarray(12, 14)], mips: n[14], edge: n[15], shrinks: n[16], flips: n[17], bare: n[18], skips: n[19], half: n[20] > 0 };
      const scene = placed(), [tint, fill, front, rim] = sizes.map(take), deep = this.pyramid(now, plan);
      if (opacity < 1) {
        const layer = this.texture('layer', ...size);
        this.pass('glass', layer, size, deep, { scene, clear: true });
        this.pass('over', now, size, layer, { values: [opacity], blend: true });
        if (front.length) {
          this.pass('front', layer, size, now, { scene, values: front, clear: true });
          this.pass('over', now, size, layer, { values: [opacity], blend: true });
        }
      } else {
        this.pass('glass', now, size, deep, { scene, blend: true });
        if (tint.length) turn('tint', scene, tint);
        if (fill.length) turn('tint', scene, fill);
        if (front.length) {
          this.pass('over', next, size, now, { values: [1] });
          this.pass('front', next, size, now, { scene, values: front, blend: true });
          [now, next] = [next, now];
        }
      }
      if (rim.length) turn('rim', scene, rim);
    }
    return [now, next];
  }

  begin(size) {
    const { gl, canvas } = this, need = size.map(side => Math.ceil(side / 128) * 128), short = need.some((side, at) => side > this.size[at]);
    this.loose = need[0] * need[1] * 2 < this.size[0] * this.size[1] ? this.loose + 1 : 0;
    if (short || this.loose > patience) {
      this.size = short ? need.map((side, at) => Math.max(side, this.size[at])) : need;
      [canvas.width, canvas.height] = this.size;
      this.loose = 0;
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);
  }

  place(made, [width, height], [x, y]) {
    const { gl, size: [, tall] } = this;
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, made.frames[0]);
    gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, null);
    gl.blitFramebuffer(0, 0, width, height, x, tall - y, x + width, tall - y - height, gl.COLOR_BUFFER_BIT, gl.NEAREST);
  }
}

export const stage = new Stage();
