import { readFileSync, writeFileSync } from 'node:fs';
import { shaders } from '../engine/Devkit/web/shader.mjs';

const root = new URL('../engine/', import.meta.url);
const programs = shaders(readFileSync(new URL('Sources/LoomUI/MetalGlassSource.swift', root), 'utf8'));
writeFileSync(new URL('Devkit/web/glsl.mjs', root), `export const programs = ${JSON.stringify(programs)};\n`);
console.log(`VERDICT ok: ${Object.keys(programs).length} shaders`);
