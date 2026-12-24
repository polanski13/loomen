import { celled, layered, passes } from './batch.mjs';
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
  constructor() { Object.assign(this, { state: 'new', known: new Map(), listeners: new Set(), size: [0, 0], loose: 0, turn: 0, padded: new Float32Array(52) }); }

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
      gl.attachShader(program, this.shader(gl.FRAGMENT_SHADER, celled(text)));
      gl.linkProgram(program);
      return [name, program];
    });
    const check = () => {
      if (this.state !== 'waiting') return;
      if (later && !made.every(([, program]) => gl.getProgramParameter(program, later.COMPLETION_STATUS_KHR))) return void setTimeout(check, 16);
      const broken = made.find(([, program]) => !gl.getProgramParameter(program, gl.LINK_STATUS));
      if (broken) console.error(`glass: ${broken[0]} ${gl.getProgramInfoLog(broken[1])}`);
      this.programs = Object.fromEntries(made.map(([name, program]) => [name, { program, ...Object.fromEntries(['scene', 'values', 'from', 'spot', 'tints', 'dst'].map(uniform => [uniform, gl.getUniformLocation(program, uniform)])) }]));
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
      made = { ...this.blank(width, height, levels, half), size: [width, height], frames: [], steps: [] };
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

  aim({ target, level, whole }) {
    const { gl } = this;
    gl.bindFramebuffer(gl.FRAMEBUFFER, target.frames[level]);
    if (whole) gl.invalidateFramebuffer(gl.FRAMEBUFFER, target.steps[level] ? [gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1] : [gl.COLOR_ATTACHMENT0]);
  }

  pass({ name, source, view, from, spot, levels, scene, values, blend, clear, under, tints }) {
    const { gl } = this, { program, ...at } = this.programs[name];
    gl.viewport(...view);
    if (clear) {
      gl.enable(gl.SCISSOR_TEST);
      gl.scissor(...view);
      gl.clearColor(0, 0, 0, 0);
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.disable(gl.SCISSOR_TEST);
    }
    gl.useProgram(program);
    gl.bindTexture(gl.TEXTURE_2D, source.texture);
    gl.uniform4f(at.from, ...from);
    gl.uniform4f(at.spot, ...spot, levels, tints?.length ?? 0);
    if (under) {
      gl.uniform1i(at.dst, 1);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, under.texture);
      gl.activeTexture(gl.TEXTURE0);
      if (tints.length) gl.uniform4fv(at.tints, tints);
    }
    if (scene) gl.uniform4fv(at.scene, scene);
    if (values) {
      this.padded.fill(0);
      this.padded.set(values);
      gl.uniform4fv(at.values, this.padded);
    }
    if (blend) {
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    } else gl.disable(gl.BLEND);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }

  run(items, pair, stay = null) {
    const rows = layered(items);
    for (const row of rows) {
      let last = null;
      for (const one of passes(row, pair, (...asked) => this.texture(...asked), row === rows.at(-1) ? stay : null)) {
        if (last?.target !== one.target || last.level !== one.level) this.aim(one);
        this.pass(last = one);
      }
    }
    return pair[0];
  }

  take() { return this.canvas.transferToImageBitmap(); }

  bake(canvas, size, items, down) {
    const { gl } = this, stay = [], pair = ['first', 'second'].map(role => this.texture(role, canvas.width, canvas.height)), [width, height] = size, tall = this.size[1] - down;
    gl.bindTexture(gl.TEXTURE_2D, pair[0].texture);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, width, height, gl.RGBA, gl.UNSIGNED_BYTE, canvas);
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER, this.run(items, pair, stay).frames[0]);
    gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, null);
    gl.blitFramebuffer(0, 0, width, height, 0, tall, width, tall - height, gl.COLOR_BUFFER_BIT, gl.NEAREST);
    if (stay.length) gl.bindFramebuffer(gl.READ_FRAMEBUFFER, pair[1].frames[0]);
    for (const [x, y, wide, high] of stay) gl.blitFramebuffer(x, y, x + wide, y + high, x, tall - y, x + wide, tall - y - high, gl.COLOR_BUFFER_BIT, gl.NEAREST);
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
}

export const stage = new Stage();
