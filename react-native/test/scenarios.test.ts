/* eslint-disable @typescript-eslint/no-explicit-any */
import * as fs from 'fs';
import * as path from 'path';
import { DecisionClient } from '../src/core/client';
import { Reporter, type TransportResult } from '../src/core/interfaces';
import type { RequestKey, Decision } from '../src/core/models';
import { StateMachine } from '../src/core/stateMachine';
import { storageKeyFor } from '../src/core/record';
import { MemoryStorage } from '../src/adapters/storage';
import { ScriptedTransport, SCENARIO_DIR, VirtualClock, fixtureBody } from './support/fakes';

type Obj = Record<string, any>;

const STATUS: Record<string, string> = {
  ok: 'ok',
  soft_update: 'softUpdate',
  force_update: 'forceUpdate',
  maintenance: 'maintenance',
};
const SOURCE: Record<string, string> = {
  network: 'network',
  cache: 'cache',
  stale_cache: 'staleCache',
  fallback: 'fallback',
};
const KNOWN_EVENTS = new Set(['check', 'foreground', 'version_changed', 'dismiss_soft', 'clock_set']);
const KNOWN_OUTCOMES = new Set(['response', 'http', 'timeout', 'network_error']);
const QUERY_KEYS = new Set(['platform', 'version', 'build', 'locale', 'os_version']);

function loadScenarios(): Obj[] {
  const files = fs.existsSync(SCENARIO_DIR)
    ? fs.readdirSync(SCENARIO_DIR).filter((f) => f.endsWith('.json')).sort()
    : [];
  if (files.length === 0) throw new Error(`No scenario files in ${SCENARIO_DIR}`);
  return files.map((f) => JSON.parse(fs.readFileSync(path.join(SCENARIO_DIR, f), 'utf8')) as Obj);
}

function script(outcomes: Obj[]): { results: TransportResult[]; bodies: Obj[] } {
  const results: TransportResult[] = [];
  const bodies: Obj[] = [];
  for (const o of outcomes) {
    if (!KNOWN_OUTCOMES.has(o['type'])) throw new Error(`Unknown network outcome type: ${o['type']}`);
    if (o['type'] === 'response') {
      const body = fixtureBody(o['fixture']);
      results.push({ type: 'response', status: o['status'], body });
      try {
        bodies.push(JSON.parse(body) as Obj);
      } catch {
        // Invalid JSON fixtures have no texts to compare.
      }
    } else if (o['type'] === 'http') {
      results.push({ type: 'response', status: o['status'], body: '' });
    } else if (o['type'] === 'timeout') {
      results.push({ type: 'timeout' });
    } else {
      results.push({ type: 'network_error' });
    }
  }
  return { results, bodies };
}

async function runScenario(scenario: Obj): Promise<void> {
  const raw = scenario['request_key'] as Obj;
  let current: RequestKey = { appKey: raw['app_key'], platform: raw['platform'], version: raw['version'] };
  if (raw['build'] !== undefined) current.build = raw['build'];
  const clock = new VirtualClock();
  const transport = new ScriptedTransport();
  const storage = new MemoryStorage();
  const errors: unknown[] = [];
  const machine = new StateMachine({
    appKey: current.appKey,
    clock,
    storage,
    client: new DecisionClient(transport, clock, 'https://check.example.test', 5000),
    reporter: new Reporter('none', (e) => errors.push(e)),
    enabled: true,
    requestKey: current,
    osVersion: scenario['os_version'],
  });
  expect(machine.decision.status).toBe('ok');
  expect(machine.decision.source).toBe('fallback');

  for (const step of scenario['steps'] as Obj[]) {
    clock.time = step['at_ms'];
    const event = step['event'] as Obj;
    const type = event['type'] as string;
    if (!KNOWN_EVENTS.has(type)) throw new Error(`Unknown event type: ${type}`);
    if (type === 'clock_set') continue;

    const { results, bodies } = script(step['network']);
    transport.script = [...results];
    transport.requests = [];
    clock.delays.length = 0;

    let decision: Decision;
    if (type === 'check') decision = await machine.check(event['force'] === true);
    else if (type === 'foreground') decision = await machine.check();
    else if (type === 'version_changed') {
      current = { appKey: current.appKey, platform: current.platform, version: event['version'] };
      if (event['build'] !== undefined) current.build = event['build'];
      machine.requestKey = current;
      decision = await machine.check();
    } else decision = await machine.dismissSoft();

    const expected = step['expect'] as Obj;
    const where = `${scenario['id']} at ${step['at_ms']} (${type})`;
    expect([where, decision.status]).toEqual([where, STATUS[expected['status']]]);
    expect([where, decision.source]).toEqual([where, SOURCE[expected['source']]]);
    expect([where, decision.shouldPrompt]).toEqual([where, expected['shouldPrompt']]);
    expect([where, transport.script.length]).toEqual([where, 0]);
    expect([where, transport.requests.length]).toEqual([where, results.length]);
    expect([where, clock.delays]).toEqual([where, results.length === 2 ? [500] : []]);

    for (const r of transport.requests) {
      const url = new URL(r.url);
      expect(url.pathname).toBe(`/v1/apps/${current.appKey}/decision`);
      expect(url.searchParams.get('platform')).toBe(current.platform);
      expect(url.searchParams.get('version')).toBe(current.version);
      expect(url.searchParams.get('build')).toBe(current.build ?? null);
      expect(url.searchParams.get('os_version')).toBe(scenario['os_version']);
      for (const k of url.searchParams.keys()) expect(QUERY_KEYS.has(k)).toBe(true);
      expect(Object.keys(r.headers)).toEqual(['X-VersionFloor-SDK']);
    }

    if (type !== 'dismiss_soft' && decision.source === 'network' && decision.status !== 'ok') {
      const body = bodies[bodies.length - 1]!;
      const texts = decision.update ? body['update'] : body['maintenance'];
      const t = decision.update ?? decision.maintenance!;
      expect(t.title).toBe(texts['title']);
      expect(t.message).toBe(texts['message']);
    }
  }
  const keys = [...storage.data.keys()];
  expect(keys.every((k) => k === storageKeyFor(current.appKey))).toBe(true);
}

const scenarios = loadScenarios();

describe('contract scenarios', () => {
  it('finds scenario files', () => {
    expect(scenarios.length).toBeGreaterThan(0);
  });

  it.each(scenarios.map((s) => [s['id'] as string, s] as const))('%s', async (_id, scenario) => {
    await runScenario(scenario);
  });
});
