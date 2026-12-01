import { MemoryStorage } from '../src/adapters/storage';
import { DecisionClient } from '../src/core/client';
import { Reporter, type TransportResult } from '../src/core/interfaces';
import type { RequestKey } from '../src/core/models';
import { decodeRecord, encodeRecord, parseBody, storageKeyFor } from '../src/core/record';
import { StateMachine } from '../src/core/stateMachine';
import { APP_KEY, ScriptedTransport, VirtualClock, fixtureBody, ok } from './support/fakes';

const KEY: RequestKey = { appKey: APP_KEY, platform: 'ios', version: '1.0.0', build: '1' };
const STORAGE_KEY = storageKeyFor(APP_KEY);

function rig(key: RequestKey = KEY) {
  const clock = new VirtualClock();
  const transport = new ScriptedTransport();
  const storage = new MemoryStorage();
  const errors: unknown[] = [];
  const machine = new StateMachine({
    appKey: APP_KEY,
    clock,
    storage,
    client: new DecisionClient(transport, clock, 'https://check.example.test', 5000),
    reporter: new Reporter('none', (e) => errors.push(e)),
    enabled: true,
    requestKey: key,
    osVersion: '17.4',
  });
  return { clock, transport, storage, machine, errors };
}

const fail: TransportResult = { type: 'network_error' };

describe('persisted record', () => {
  it('round-trips a response and its dismissals', () => {
    const response = parseBody(fixtureBody('soft_update.json'))!;
    const blob = encodeRecord({ key: KEY, response, fetchedAt: 5, dismissals: { k: 3 } });
    expect(decodeRecord(blob)).toEqual({ key: KEY, response, fetchedAt: 5, dismissals: { k: 3 } });
  });

  it.each([null, '', 'not json', '[]', '{"v":2}', '{"v":1,"key":{}}'])('treats %j as no record', (blob) => {
    expect(decodeRecord(blob)).toBeNull();
  });

  it('refetches over a corrupt blob', async () => {
    const r = rig();
    r.storage.data.set(STORAGE_KEY, '{broken');
    r.transport.script = [ok(200, 'force_update.json')];
    const d = await r.machine.check();
    expect(d.source).toBe('network');
    expect(r.transport.requests).toHaveLength(1);
  });

  it('discards and clears the record when the request key changes', async () => {
    const r = rig();
    r.transport.script = [ok(200, 'soft_update.json')];
    await r.machine.check();
    r.machine.requestKey = { ...KEY, version: '2.0.0' };
    r.transport.script = [fail, fail];
    const d = await r.machine.check();
    expect(d.source).toBe('fallback');
    expect(r.storage.data.has(STORAGE_KEY)).toBe(false);
  });

  it('keeps the record when only os_version changes', async () => {
    const r = rig();
    r.transport.script = [ok()];
    await r.machine.check();
    r.machine.osVersion = '18.0';
    expect((await r.machine.check()).source).toBe('cache');
    expect(r.transport.requests).toHaveLength(1);
  });

  it('does not store os_version or locale in the record key', async () => {
    const r = rig();
    r.transport.script = [ok()];
    await r.machine.check();
    const blob = r.storage.data.get(STORAGE_KEY)!;
    expect(blob).not.toContain('17.4');
    expect(Object.keys(JSON.parse(blob).key).sort()).toEqual(['app_key', 'build', 'platform', 'version']);
  });

  it('marks a record from the future expired and fails open on a failed check', async () => {
    const r = rig();
    r.clock.time = 10_000;
    r.transport.script = [ok(200, 'force_update.json')];
    await r.machine.check();
    r.clock.time = 5_000;
    r.transport.script = [fail, fail];
    const d = await r.machine.check();
    expect([d.status, d.source]).toEqual(['ok', 'fallback']);
    expect(r.storage.data.has(STORAGE_KEY)).toBe(false);
  });

  it('keeps a dismissal through a failed check that clears a blocking response', async () => {
    const r = rig();
    r.transport.script = [ok(200, 'soft_update.json')];
    await r.machine.check();
    await r.machine.dismissSoft();
    const before = decodeRecord(r.storage.data.get(STORAGE_KEY) ?? null)!;
    const promptKey = Object.keys(before.dismissals)[0]!;
    r.clock.time = 10_000_000;
    r.transport.script = [ok(200, 'force_update.json')];
    await r.machine.check(true);
    r.clock.time = 999_999_999;
    r.transport.script = [fail, fail];
    await r.machine.check(true);
    const after = decodeRecord(r.storage.data.get(STORAGE_KEY) ?? null)!;
    expect(after.response).toBeUndefined();
    expect(after.dismissals[promptKey]).toBeDefined();
  });
});
