// Scenario runner for the reference client. Fixtures are resolved through a callback so the
// runner itself does no file IO. See sdks/contract/README.md for the rules it enforces.
import {
  ReferenceClient,
  type Decision,
  type Mutation,
  type RequestKey,
  type Source,
  type Status,
  type Storage,
  type TransportRequest,
  type TransportResult,
} from './state-machine';

export type Outcome =
  | { type: 'response'; fixture: string; status: number }
  | { type: 'timeout' }
  | { type: 'network_error' }
  | { type: 'http'; status: number };

export type ScenarioEvent =
  | { type: 'check'; force?: boolean }
  | { type: 'foreground' }
  | { type: 'dismiss_soft' }
  | { type: 'version_changed'; version: string; build?: string }
  | { type: 'clock_set' };

export interface Expectation {
  status: Status;
  source: Source;
  shouldPrompt: boolean;
}

export interface Step {
  at_ms: number;
  event: ScenarioEvent;
  network?: Outcome[];
  expect?: Expectation;
}

export interface Scenario {
  id: string;
  group: string;
  description: string;
  request_key: RequestKey;
  os_version: string;
  steps: Step[];
}

export interface RunResult {
  id: string;
  errors: string[];
}

class MemoryStorage implements Storage {
  private blob: string | null = null;
  load(): string | null {
    return this.blob;
  }
  save(blob: string): void {
    this.blob = blob;
  }
  clear(): void {
    this.blob = null;
  }
}

function texts(body: Uint8Array): { title: unknown; message: unknown } {
  const doc = JSON.parse(new TextDecoder().decode(body)) as Record<string, Record<string, unknown>>;
  const part = doc['update'] ?? doc['maintenance'] ?? {};
  return { title: part['title'], message: part['message'] };
}

export async function runScenario(
  scenario: Scenario,
  loadFixture: (name: string) => Uint8Array,
  mutation?: Mutation,
): Promise<RunResult> {
  const errors: string[] = [];
  let now = 0;
  let queue: Outcome[] = [];
  let stepIndex = 0;
  const served: { body: Uint8Array | null } = { body: null };
  let current: RequestKey = { ...scenario.request_key };
  const fail = (index: number, text: string): void => {
    errors.push(`step ${index}: ${text}`);
  };

  const client = new ReferenceClient({
    requestKey: scenario.request_key,
    osVersion: scenario.os_version,
    clock: { now: () => now },
    storage: new MemoryStorage(),
    mutation,
    transport: {
      get(request: TransportRequest): Promise<TransportResult> {
        const q = request.query;
        if (q['os_version'] !== scenario.os_version) {
          fail(stepIndex, `os_version query is ${JSON.stringify(q['os_version'])}`);
        }
        if (request.appKey !== current.app_key || q['platform'] !== current.platform) {
          fail(stepIndex, 'app key or platform does not match the request key');
        }
        if (q['version'] !== current.version || q['build'] !== current.build) {
          fail(stepIndex, 'version or build does not match the request key');
        }
        const outcome = queue.shift();
        if (!outcome) {
          fail(stepIndex, 'transport call without a scripted outcome');
          return Promise.resolve({ type: 'network_error' });
        }
        if (outcome.type === 'timeout' || outcome.type === 'network_error') {
          return Promise.resolve({ type: outcome.type });
        }
        if (outcome.type === 'http') {
          return Promise.resolve({
            type: 'response',
            status: outcome.status,
            body: new Uint8Array(),
          });
        }
        const body = loadFixture(outcome.fixture);
        if (outcome.status === 200) served.body = body;
        return Promise.resolve({ type: 'response', status: outcome.status, body });
      },
    },
  });

  for (const [index, step] of scenario.steps.entries()) {
    stepIndex = index;
    now = step.at_ms;
    queue = [...(step.network ?? [])];
    served.body = null;
    const event = step.event;
    let decision: Decision | null = null;
    if (event.type === 'check') decision = await client.check(event.force === true);
    else if (event.type === 'foreground') decision = await client.check();
    else if (event.type === 'dismiss_soft') decision = client.dismissSoft();
    else if (event.type === 'version_changed') {
      current = { ...current, version: event.version };
      if (event.build === undefined) delete current.build;
      else current.build = event.build;
      decision = await client.versionChanged(event.version, event.build);
    }
    if (queue.length > 0) fail(index, `${queue.length} scripted outcome(s) not consumed`);
    if (decision === null) continue;
    const want = step.expect;
    if (!want) {
      fail(index, 'missing expect');
      continue;
    }
    if (
      decision.status !== want.status ||
      decision.source !== want.source ||
      decision.shouldPrompt !== want.shouldPrompt
    ) {
      const got = {
        status: decision.status,
        source: decision.source,
        shouldPrompt: decision.shouldPrompt,
      };
      fail(index, `expected ${JSON.stringify(want)} got ${JSON.stringify(got)}`);
    }
    if (decision.source === 'network' && decision.status !== 'ok' && served.body) {
      const sent = texts(served.body);
      if (decision.title !== sent.title || decision.message !== sent.message) {
        fail(index, 'decision texts differ from the served fixture');
      }
    }
  }
  return { id: scenario.id, errors };
}
