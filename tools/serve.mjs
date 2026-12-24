import { createServer } from 'node:http';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { extname, join, normalize } from 'node:path';
const types = { '.css': 'text/css; charset=utf-8', '.loom': 'text/plain; charset=utf-8', '.svg': 'image/svg+xml', '.html': 'text/html; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.wasm': 'application/wasm', '.png': 'image/png', '.gif': 'image/gif', '.webm': 'video/webm', '.mp4': 'video/mp4', '.json': 'application/json' };
export const serve = (site, port = 0) => new Promise(done => { const made = createServer((request, reply) => {
  const path = normalize(decodeURIComponent(new URL(request.url, 'http://localhost').pathname)), file = join(site, path === '/' ? 'index.html' : path);
  if (!file.startsWith(site + '/') || !existsSync(file) || !statSync(file).isFile()) return void reply.writeHead(404).end();
  const packed = existsSync(`${file}.br`) && /\bbr\b/.test(request.headers['accept-encoding'] ?? '');
  const body = readFileSync(packed ? `${file}.br` : file);
  reply.writeHead(200, { 'content-type': types[extname(file)] ?? 'application/octet-stream', 'content-length': body.length, 'cache-control': 'no-store', ...packed && { 'content-encoding': 'br' } }).end(body);
}).listen(port, '127.0.0.1', () => { made.unref(); done(`http://localhost:${made.address().port}/`); }); });
if (process.argv[1] === import.meta.filename) {
  setInterval(() => {}, 1 << 30);
  console.log(await serve(join(import.meta.dirname, '..', process.argv[2] ?? 'build/demo'), Number(process.env.PORT ?? 4174)));
}
