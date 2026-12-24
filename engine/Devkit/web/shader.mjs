const heads = /^(?:static|fragment|kernel) [\w ]*?(\w+)\(/;

const functions = source => {
  const found = new Map(), lines = source.split('\n');
  for (let at = 0; at < lines.length; at++) {
    const name = lines[at].match(heads)?.[1];
    if (!name) continue;
    let depth = 0, end = at, opened = false;
    for (; end < lines.length; end++) {
      for (const mark of lines[end]) if (mark === '{') { depth++; opened = true; } else if (mark === '}') depth--;
      if (opened && !depth) break;
    }
    const text = lines.slice(at, end + 1).join('\n');
    if (!found.has(name)) found.set(name, text);
    at = end;
  }
  return found;
};

const closing = (text, start) => {
  let depth = 0;
  for (let at = start; at < text.length; at++) if (text[at] === '(') depth++; else if (text[at] === ')' && !--depth) return at;
  throw new Error(`no closing bracket in ${text.slice(start, start + 60)}`);
};

const split = text => {
  const parts = [];
  let depth = 0, from = 0;
  for (let at = 0; at < text.length; at++) {
    if (text[at] === '(') depth++; else if (text[at] === ')') depth--;
    else if (text[at] === ',' && !depth) { parts.push(text.slice(from, at).trim()); from = at + 1; }
  }
  return [...parts, text.slice(from).trim()];
};

const calls = (text, pattern, replace) => {
  for (let from = 0; ;) {
    pattern.lastIndex = from;
    const match = pattern.exec(text);
    if (!match) return text;
    const open = match.index + match[0].length - 1, end = closing(text, open), made = replace(match, split(text.slice(open + 1, end)));
    text = text.slice(0, match.index) + made + text.slice(end + 1);
    from = match.index + 1;
  }
};

const sampled = ([, image], [sampler, place, level]) => /^s(Pix|PixLinear)$/.test(sampler)
  ? `textureLod(${image}, (${place}) / vec2(textureSize(${image}, 0)), 0.0)`
  : `textureLod(${image}, ${place}, ${level.replace(/^level\((.*)\)$/s, '$1')})`;

const chosen = (match, [no, yes, test]) => {
  const [, left, sign, right] = test.match(/^(.*?) ([<>]) (.*)$/s), pick = /^(0|hi)$/.test(right) ? 'pick' : 'mix', whole = /^(0|0\.0)$/.test(right) ? `${left} * 0${right === '0' ? '' : '.0'}` : right;
  return `${pick}(${no}, ${yes}, ${sign === '<' ? 'lessThan' : 'greaterThan'}(${left}, ${whole}))`;
};

const types = { half: 'float', half2: 'vec2', half3: 'vec3', half4: 'vec4', float2: 'vec2', float3: 'vec3', float4: 'vec4', int2: 'ivec2', uint2: 'uvec2' };

const translate = (text, name) => {
  const entry = /^(fragment|kernel)/.test(text);
  text = text.replace(/#pragma[^\n]*/g, '').replace(/\[\[[^\]]*(?:\([^)]*\))?[^\]]*\]\]/g, '');
  if (entry) text = `void main() {${text.slice(text.indexOf('{') + 1)}`;
  text = text.replace(/^static /, '').replace(/,?\s*constant (?:float|int)\* \w+/g, '').replace(/texture2d<[^>]*> (\w+)/g, 'sampler2D $1');
  text = text.replace(/, [UP]\)/g, ')').replace(/\(U\)/g, '()').replace(/(\d)h\b/g, '$1').replace(/\bconst bool\b/g, 'bool');
  if (name !== 'glass_frag') text = text.replace(/\b(?:M|V|R|P|Fp)\[([^\]]+)\]/g, 'P($1)').replace(/, [MVR],/g, ',');
  text = text.replace(/(\w+)\.get_width\((?:0)?\)/g, 'textureSize($1, 0).x').replace(/(\w+)\.get_height\((?:0)?\)/g, 'textureSize($1, 0).y');
  text = calls(text, /(\w+)\.sample\(/g, sampled);
  text = calls(text, /(\w+)\.read\(/g, ([, image], [place]) => `texelFetch(${image}, ivec2(${place}), 0)`);
  text = calls(text, /\bselect\(/g, chosen);
  text = text.replace(/any\((\w+) ([<>]) (\w+)\)/g, (_, a, sign, b) => `any(${sign === '<' ? 'lessThan' : 'greaterThan'}(${a}, ${b === '0' ? 'ivec2(0)' : b}))`);
  text = text.replace(/\b(half[234]?|float[234]|u?int2)\b/g, type => types[type]);
  text = text.replace(/\b(vec[234]) (\w+) = 0\.0;/g, '$1 $2 = $1(0.0);').replace(/\bvec2 shSdf = 0\.0, ringSdf = 0\.0;/, 'vec2 shSdf = vec2(0.0), ringSdf = vec2(0.0);');
  text = text.replace(/\brint\(/g, 'roundEven(').replace(/\brsqrt\(/g, 'inverted(').replace(/in\.position/g, 'gl_FragCoord').replace(/discard_fragment\(\)/g, 'discard');
  if (!entry) return text;
  text = text.replace(/\breturn;/g, '{ discard; }').replace(/\breturn ([^;]+);/g, '{ made = $1; return; }');
  text = text.replace(/\buvec2\(gid\)|\bivec2\(gid\)|\bvec2\(gid\)/g, cast => cast.startsWith('vec2') ? 'floor(gl_FragCoord.xy)' : `${cast.split('(')[0]}(gl_FragCoord.xy)`).replace(/\bgid\.([xy])/g, 'uint(gl_FragCoord.$1)').replace(/\bgid\b/g, 'uvec2(gl_FragCoord.xy)');
  return calls(text, /(dst)\.write\(/g, (_, [value]) => `made = ${value}`);
};

const head = whole => `#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec4 scene[83];
uniform vec4 values[13];
out vec4 made;
#define F(i) scene[(i) >> 2][(i) & 3]
#define F2(i) vec2(F(i), F((i) + 1))
#define F4(i) vec4(F(i), F((i) + 1), F((i) + 2), F((i) + 3))
#define HF(i) F(i)
#define H2(i) F2(i)
#define HM(i) F4(i)
#define P(i) ${whole ? 'int(values[(i) >> 2][(i) & 3])' : 'values[(i) >> 2][(i) & 3]'}
#define EPS_H 0.00010001659393310547
#define EPS_HF 0.00010001659393310547
float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec2 saturate(vec2 x) { return clamp(x, 0.0, 1.0); }
vec3 saturate(vec3 x) { return clamp(x, 0.0, 1.0); }
vec4 saturate(vec4 x) { return clamp(x, 0.0, 1.0); }
float fma(float a, float b, float c) { return a * b + c; }
vec2 fma(vec2 a, vec2 b, vec2 c) { return a * b + c; }
vec3 fma(vec3 a, vec3 b, vec3 c) { return a * b + c; }
vec4 fma(vec4 a, vec4 b, vec4 c) { return a * b + c; }
ivec2 pick(ivec2 a, ivec2 b, bvec2 test) { return ivec2(test.x ? b.x : a.x, test.y ? b.y : a.y); }
float inverted(float x) { return inversesqrt(max(x, 1e-20)); }
`;

const shape = ['lg_pt', 'lg_sub_origin', 'supercircle_sdf', 'sdf_finish', 'compute_sdf_with_mode', 'element_sdf', 'sdf_union', 'shape_local', 'shape_disp_scale', 'scene_sdf'];
const soft = ['lg_pt', 'sdf_union', 'shape_local', 'shape_disp_scale', 'supercircle_sdf_h', 'sdf_finish_h', 'compute_sdf_with_mode_h', 'element_sdf_h', 'scene_sdf_h', 'displaced_uv', 'displaced_uv_half', 'lod_for_radius_h', 'bevel_h', 'gauss_cdf_h', 'flush_h', 'unpremul_flush_h', 'face_matrix_h', 'tap4_h', 'aberrate_texture_h'];
const programs = {
  capture: { image: 'src', uses: ['lg_capture'] },
  base: { image: 'cap', uses: ['lg_fetch', 'lg_copy_base'], whole: true },
  blur: { image: 'cap', uses: ['lg_fetch', 'lg_box', 'lg_flush', 'lg_diamond', 'lg_copy_blur'], whole: true },
  down: { image: 'src', uses: ['lg_flush', 'lg_diamond', 'lg_tap', 'lg_downsample'] },
  glass: { image: 'tex', uses: [...soft, 'glass_frag'] },
  tint: { image: 'dst', uses: [...shape, 'bezier_y', 'vibrant_src', 'tint_frag'] },
  front: { image: 'content', uses: [...shape, 'bevel', 'foreground_frag'] },
  rim: { image: 'dst', uses: [...shape, 'vibrant_src', 'vibrant_sover', 'rim_frag'] },
  joined: { image: 'tex', uses: [...soft, ...shape.filter(name => !soft.includes(name)), 'bezier_y', 'vibrant_src', 'vibrant_sover'], steps: ['glass_frag', 'tint_frag', 'rim_frag'] },
};

const joining = steps => `uniform sampler2D dst;
uniform vec4 tints[9];
vec4 under;
vec4 stored(vec4 color) { return floor(saturate(color) * 255.0 + 0.5) / 255.0; }
${steps[0].replace('void main()', 'void glassed()').replace(/\bdiscard;/g, '{ made = vec4(0.0); return; }')}
#undef P
#define P(i) tints[(i) >> 2][(i) & 3]
${steps[1].replace('void main()', 'void tinted()').replace(/texelFetch\(dst, .*, 0\);/, 'under;')}
#undef P
#define P(i) values[(i) >> 2][(i) & 3]
${steps[2].replace('void main()', 'void rimmed()').replace(/texelFetch\(dst, .*, 0\);/, 'under;')}
void main() {
under = own(dst);
glassed();
made = saturate(made);
under = stored(made + under * (1.0 - made.a));
if (spot.w > 0.0) {
tinted();
under = stored(made);
}
rimmed();
}`;

export const shaders = source => {
  const known = functions(source), names = [...source.matchAll(/^#define (U_\w+) (\d+)$/gm)].map(([, name, value]) => [name, value]);
  const weights = [...source.matchAll(/^constant half (W\d) = ([\d.]+)h;$/gm)].map(([, name, value]) => `const float ${name} = ${value};\n`).join('');
  return Object.fromEntries(Object.entries(programs).map(([key, { image, uses, whole, steps }]) => {
    const read = name => {
      if (!known.has(name)) throw new Error(`the shader has no function ${name}`);
      return translate(known.get(name), name);
    }, body = uses.map(read).join('\n') + (steps ? `\n${joining(steps.map(read))}` : '');
    const constants = names.filter(([name]) => new RegExp(`\\b${name}\\b`).test(body)).map(([name, value]) => `#define ${name} ${value}\n`).join('');
    return [key, `${head(whole)}${constants}${/\bW\d\b/.test(body) ? weights : ''}uniform sampler2D ${image};\n${body}`.replace(/\n\s*\n/g, '\n').replace(/^ +/gm, '')];
  }));
};
