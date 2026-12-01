import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { startStub } from './stub-server.mjs';

const lines = [];
const { server, port } = await startStub({ fixture: 'ok', printHeaders: true, log: (l) => lines.push(l) });
after(() => server.close());
const base = `http://127.0.0.1:${port}`;
const dec = () => fetch(`${base}/v1/apps/key/decision?platform=ios`, { headers: { 'user-agent': 'test-agent/1' } });

test('serves a fixture with no-store', async () => {
  const r = await dec();
  assert.equal(r.status, 200);
  assert.equal(r.headers.get('cache-control'), 'no-store');
  assert.equal((await r.json()).status, 'ok');
});

test('switches fixture', async () => {
  await fetch(`${base}/__set?fixture=force_update`);
  assert.equal((await (await dec()).json()).status, 'force_update');
});

test('switches to HTTP 503', async () => {
  await fetch(`${base}/__set?http=503`);
  assert.equal((await dec()).status, 503);
});

test('unknown fixture answers 500 and keeps running', async () => {
  await fetch(`${base}/__set?fixture=nope`);
  assert.equal((await dec()).status, 500);
  await fetch(`${base}/__set?fixture=ok`);
  assert.equal((await dec()).status, 200);
});

test('counts decision requests and prints the user agent', async () => {
  assert.equal(await (await fetch(`${base}/__requests`)).text(), '5');
  assert.ok(lines.includes('user-agent: test-agent/1'));
  assert.ok(lines.includes('query: ?platform=ios'));
});

test('ttl override rewrites cache.ttl_seconds and can be cleared', async () => {
  await fetch(`${base}/__set?fixture=force_update&ttl=2`);
  assert.equal((await (await dec()).json()).cache.ttl_seconds, 2);
  await fetch(`${base}/__set?ttl=`);
  assert.equal((await (await dec()).json()).cache.ttl_seconds, 300);
});
