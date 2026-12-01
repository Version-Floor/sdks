import * as fs from 'fs';
import * as path from 'path';
import type {
  Clock,
  Transport,
  TransportRequest,
  TransportResult,
} from '../../src/core/interfaces';

export const CONTRACT_DIR = path.resolve(__dirname, '../../../contract');
export const SCENARIO_DIR = path.join(CONTRACT_DIR, 'scenarios');
export const FIXTURE_DIR = path.join(CONTRACT_DIR, 'fixtures', 'responses');

export const APP_KEY = 'vf_pub_abcdefghijklmnopqrstuvwx';

export class VirtualClock implements Clock {
  time = 0;
  readonly delays: number[] = [];

  now(): number {
    return this.time;
  }

  delay(ms: number): Promise<void> {
    this.delays.push(ms);
    return Promise.resolve();
  }
}

export class ScriptedTransport implements Transport {
  script: TransportResult[] = [];
  requests: TransportRequest[] = [];

  get(request: TransportRequest): Promise<TransportResult> {
    this.requests.push(request);
    const next = this.script.shift();
    return Promise.resolve(next ?? { type: 'network_error', cause: new Error('unscripted call') });
  }
}

export function fixtureBody(name: string): string {
  return fs.readFileSync(path.join(FIXTURE_DIR, name)).toString('utf8');
}

export function ok(status = 200, name = 'ok.json'): TransportResult {
  return { type: 'response', status, body: fixtureBody(name) };
}
