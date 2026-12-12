import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import Ajv2020 from 'ajv/dist/2020.js';
import { describe, expect, it } from 'vitest';
import { runScenario, type Scenario } from './runner';
import {
  MAX_BODY_BYTES,
  clientResult,
  parseResponse,
  type ClientResult,
  type Mutation,
} from './state-machine';

const root = fileURLToPath(new URL('..', import.meta.url));
const fixtureDir = join(root, 'fixtures/responses');
const scenarioDir = join(root, 'scenarios');

function readJson(path: string): unknown {
  return JSON.parse(readFileSync(path, 'utf8'));
}

const ajv = new Ajv2020({ allErrors: true });
const validateScenario = ajv.compile(
  readJson(join(root, 'schemas/scenario.schema.json')) as object,
);
const validateManifest = ajv.compile(
  readJson(join(root, 'schemas/manifest.schema.json')) as object,
);

interface ManifestEntry {
  file: string;
  server_valid: boolean;
  client_result: ClientResult;
}
const manifest = readJson(join(fixtureDir, 'manifest.json')) as { fixtures: ManifestEntry[] };
const scenarioFiles = readdirSync(scenarioDir)
  .filter((name) => name.endsWith('.json'))
  .sort();
const scenarios = scenarioFiles.map((name) => readJson(join(scenarioDir, name)) as Scenario);

function loadFixture(name: string): Uint8Array {
  return new Uint8Array(readFileSync(join(fixtureDir, name)));
}

async function runAll(mutation?: Mutation) {
  return Promise.all(scenarios.map((scenario) => runScenario(scenario, loadFixture, mutation)));
}

describe('schemas', () => {
  it('validates the manifest', () => {
    expect(validateManifest(manifest), JSON.stringify(validateManifest.errors)).toBe(true);
  });

  it('validates every scenario, named after its id', () => {
    for (const [index, scenario] of scenarios.entries()) {
      expect(
        validateScenario(scenario),
        `${scenarioFiles[index]}: ${ajv.errorsText(validateScenario.errors)}`,
      ).toBe(true);
      expect(scenarioFiles[index]).toBe(`${scenario.id}.json`);
    }
  });

  it('rejects a clock_set step that carries an expectation', () => {
    const bad = structuredClone(scenarios[0]) as Scenario;
    bad.steps = [
      {
        at_ms: 0,
        event: { type: 'clock_set' },
        expect: { status: 'ok', source: 'fallback', shouldPrompt: false },
      },
    ];
    expect(validateScenario(bad)).toBe(false);
  });
});

describe('response fixtures', () => {
  it('lists every file of the directory', () => {
    const files = readdirSync(fixtureDir)
      .filter((name) => name !== 'manifest.json')
      .sort();
    expect(manifest.fixtures.map((entry) => entry.file).sort()).toEqual(files);
  });

  it.each(manifest.fixtures)('$file reaches its client_result', (entry) => {
    expect(clientResult(loadFixture(entry.file))).toBe(entry.client_result);
  });

  it('fails the hostile URL fixtures and accepts the custom store host', () => {
    const result = (file: string) => clientResult(loadFixture(file));
    for (const name of ['javascript', 'intent', 'file']) {
      expect(result(`hostile_url_${name}.json`)).toBe('failure');
    }
    expect(result('force_update_custom_store_host.json')).toBe('force_update');
    expect(loadFixture('oversized_strings.json').byteLength).toBeGreaterThan(MAX_BODY_BYTES);
  });

  // A client generated from the published document must agree with the SDKs (D-93).
  it.each(manifest.fixtures)('$file: openapi.json 200 schema gives $client_result', (entry) => {
    const openapi = readJson(join(root, 'openapi.json')) as {
      paths: Record<string, { get: { responses: Record<string, unknown> } }>;
    };
    const response = openapi.paths['/v1/apps/{appKey}/decision']?.get.responses['200'] as {
      content: { 'application/json': { schema: object } };
    };
    const validate = ajv.compile(response.content['application/json'].schema);
    const bytes = loadFixture(entry.file);
    let result = 'failure';
    if (bytes.byteLength > 0 && bytes.byteLength <= MAX_BODY_BYTES) {
      try {
        const doc = JSON.parse(new TextDecoder().decode(bytes)) as { status: string };
        if (validate(doc)) {
          const known = ['soft_update', 'force_update', 'maintenance'];
          result = known.includes(doc.status) ? doc.status : 'ok';
        }
      } catch {
        result = 'failure';
      }
    }
    expect(result).toBe(entry.client_result);
  });

  it('drops a hostile maintenance link and keeps a valid one', () => {
    const link = (file: string) => parseResponse(loadFixture(file))?.link ?? null;
    expect(link('maintenance_hostile_link.json')).toBeNull();
    expect(link('maintenance_with_link.json')).toEqual({
      label: 'Status page',
      url: 'https://status.example.com',
    });
  });

  it('keeps valid fixtures inside the TTL caps of 04 section 5.2', () => {
    for (const entry of manifest.fixtures.filter((e) => e.client_result !== 'failure')) {
      const doc = JSON.parse(new TextDecoder().decode(loadFixture(entry.file))) as {
        status: string;
        cache: { ttl_seconds: number };
      };
      if (doc.status === 'force_update') expect(doc.cache.ttl_seconds).toBeLessThanOrEqual(300);
      if (doc.status === 'maintenance') expect(doc.cache.ttl_seconds).toBeLessThanOrEqual(60);
    }
  });
});

describe('scenarios', () => {
  it('references only existing fixtures', () => {
    const listed = new Set(manifest.fixtures.map((entry) => entry.file));
    for (const scenario of scenarios) {
      for (const step of scenario.steps) {
        for (const outcome of step.network ?? []) {
          if (outcome.type === 'response')
            expect(listed.has(outcome.fixture), `${scenario.id}: ${outcome.fixture}`).toBe(true);
        }
      }
    }
  });

  it('has at least 30 scenarios and all 14 groups', () => {
    expect(scenarios.length).toBeGreaterThanOrEqual(30);
    const groups = new Set(scenarios.map((scenario) => scenario.group));
    expect(groups.size).toBe(14);
  });

  it('contains every required case by id', () => {
    const ids = new Set(scenarios.map((scenario) => scenario.id));
    const required = [
      'network_failure_429_no_retry_no_cache',
      'network_failure_5xx_retries_once_then_succeeds',
      'network_failure_5xx_retries_once_then_fallback',
      'network_failure_network_error_retries_once_then_succeeds',
      'network_failure_network_error_retries_once_then_fallback',
      'network_failure_timeout_no_cache',
      'network_failure_timeout_with_force_cache',
      'stale_window_force_last_ms_inside',
      'stale_window_force_boundary_expired',
      'stale_window_maintenance_last_ms_inside',
      'stale_window_maintenance_boundary_expired',
      'stale_window_soft_never_stale',
      'stale_window_ok_never_stale',
      'clock_rollback_force_cache_refetch',
      'clock_rollback_force_cache_network_error_fails_open',
      'malformed_hostile_maintenance_link_dropped',
      'soft_dismissal_respected_until_reprompt',
      'soft_dismissal_new_prompt_key_prompts_at_once',
      'maintenance_lifecycle_polling_until_recovery',
      'maintenance_force_pending_then_force_then_ok',
      'cache_expiry_force_foreground_after_ttl_released_by_ok',
      'platform_fields_long_build_and_os_version',
      'normal_force_update_custom_store_host',
    ];
    for (const id of required) expect(ids.has(id), id).toBe(true);
  });

  it('keeps the long build and os_version at their stated lengths', () => {
    const scenario = scenarios.find((s) => s.id === 'platform_fields_long_build_and_os_version');
    expect(scenario?.request_key.build).toMatch(/^\d{15}$/);
    expect(scenario?.os_version).toHaveLength(32);
  });

  it('passes every scenario in the reference runner', async () => {
    const results = await runAll();
    expect(results.filter((r) => r.errors.length > 0)).toEqual([]);
  });
});

describe('mutations', () => {
  const failing = async (mutation: Mutation) =>
    (await runAll(mutation)).filter((r) => r.errors.length > 0).map((r) => r.id);

  it('fails when a 429 is retried', async () => {
    expect(await failing({ retryOn429: true })).toContain('network_failure_429_no_retry_no_cache');
  });

  it('fails when the stale window is off by one', async () => {
    expect(await failing({ staleOffByOne: true })).toContain('stale_window_force_boundary_expired');
  });

  it('fails when clock rollback is ignored', async () => {
    expect(await failing({ ignoreClockRollback: true })).toContain(
      'clock_rollback_force_cache_refetch',
    );
    expect(await failing({ ignoreClockRollback: true })).toContain(
      'clock_rollback_force_cache_network_error_fails_open',
    );
  });

  it('fails when a rolled-back blocking record is not cleared', async () => {
    expect(await failing({ keepRolledBackRecord: true })).toContain(
      'clock_rollback_force_cache_network_error_fails_open',
    );
  });

  it('fails when a future-dated dismissal is kept', async () => {
    expect(await failing({ keepFutureDismissals: true })).toContain(
      'soft_dismissal_future_dated_prompts_again',
    );
  });

  it('fails when a transport call lacks os_version', async () => {
    const ids = await failing({ dropOsVersion: true });
    expect(ids).toContain('normal_ok');
  });
});
