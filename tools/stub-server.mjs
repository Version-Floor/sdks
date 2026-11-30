#!/usr/bin/env node
// Stub decision server for SDK smoke tests. Binds 127.0.0.1 only.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const dir = join(dirname(fileURLToPath(import.meta.url)), '..', 'contract', 'fixtures', 'responses');
const NAME = /^[A-Za-z0-9_-]+$/;

export function startStub({ port = 0, fixture = 'ok', printHeaders = false, log = console.log } = {}) {
  let current = { fixture, http: null };
  let count = 0;
  const server = createServer(async (req, res) => {
    const url = new URL(req.url ?? '/', 'http://127.0.0.1');
    const send = (code, body, type = 'text/plain') => {
      res.writeHead(code, { 'Content-Type': type, 'Cache-Control': 'no-store' });
      res.end(body);
    };
    if (url.pathname === '/__set') {
      const f = url.searchParams.get('fixture');
      const h = url.searchParams.get('http');
      const code = h === null ? null : Number(h);
      if (h !== null && !(Number.isInteger(code) && code >= 100 && code <= 599)) {
        return send(400, 'http must be an integer from 100 to 599');
      }
      if (f !== null) current = { fixture: f, http: null };
      if (code !== null) current = { ...current, http: code };
      return send(200, 'ok');
    }
    if (url.pathname === '/__requests') return send(200, String(count));
    if (req.method === 'GET' && /^\/v1\/apps\/[^/]+\/decision$/.test(url.pathname)) {
      count += 1;
      if (printHeaders) log(`user-agent: ${req.headers['user-agent'] ?? ''}`);
      if (current.http !== null) return send(current.http, '{}', 'application/json');
      try {
        if (!NAME.test(current.fixture)) throw new Error('bad fixture name');
        return send(200, await readFile(join(dir, `${current.fixture}.json`)), 'application/json');
      } catch {
        return send(500, `unknown fixture: ${current.fixture}`);
      }
    }
    return send(404, 'not found');
  });
  return new Promise((resolve) => {
    server.listen(port, '127.0.0.1', () => resolve({ server, port: server.address().port }));
  });
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const a = process.argv.slice(2);
  const get = (k, d) => (a.includes(k) ? a[a.indexOf(k) + 1] : d);
  const { port } = await startStub({
    port: Number(get('--port', 8787)),
    fixture: get('--fixture', 'ok'),
    printHeaders: a.includes('--print-headers'),
  });
  console.log(`stub server on http://127.0.0.1:${port}`);
}
