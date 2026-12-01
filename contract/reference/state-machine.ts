// Reference client state machine (06 section 4, 05 section 12.1). It proves the scenarios are
// self-consistent; no SDK may copy it. It imports nothing from packages/*.

export type Status = 'ok' | 'soft_update' | 'force_update' | 'maintenance';
export type Source = 'network' | 'cache' | 'stale_cache' | 'fallback';
export type ClientResult = Status | 'failure';

export interface RequestKey {
  app_key: string;
  platform: string;
  version: string;
  build?: string;
}

export interface Clock {
  now(): number;
}

export type TransportResult =
  | { type: 'response'; status: number; body: Uint8Array }
  | { type: 'timeout' }
  | { type: 'network_error' };

export interface TransportRequest {
  appKey: string;
  query: Record<string, string>;
}

export interface Transport {
  get(request: TransportRequest): Promise<TransportResult>;
}

export interface Storage {
  load(): string | null;
  save(blob: string): void;
  clear(): void;
}

/** Deliberate breakages used by the mutation tests; never set in normal runs. */
export interface Mutation {
  retryOn429?: boolean;
  staleOffByOne?: boolean;
  ignoreClockRollback?: boolean;
  keepRolledBackRecord?: boolean;
  dropOsVersion?: boolean;
  keepFutureDismissals?: boolean;
}

export interface Decision {
  status: Status;
  source: Source;
  shouldPrompt: boolean;
  promptKey: string | null;
  title: string | null;
  message: string | null;
}

export const MAX_BODY_BYTES = 65_536;
const ALLOWED_SCHEMES = new Set(['https', 'itms-apps', 'market']);

interface Parsed {
  status: Status;
  promptKey: string | null;
  title: string | null;
  message: string | null;
  repromptMs: number;
  link: { label: string; url: string } | null;
  ttlMs: number;
  staleMs: number;
}

interface CacheRecord {
  requestKey: RequestKey;
  response: Parsed;
  fetchedAt: number;
  dismissals: Record<string, number>;
}

type Obj = Record<string, unknown>;

function isObj(value: unknown): value is Obj {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function nonNegInt(value: unknown): value is number {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0;
}

function schemeOk(url: unknown): boolean {
  if (typeof url !== 'string') return false;
  const match = /^([A-Za-z][A-Za-z0-9+.-]*):/.exec(url);
  return match !== null && ALLOWED_SCHEMES.has((match[1] ?? '').toLowerCase());
}

/** The validity rule of 06 section 4 plus the body size cap and the cache numbers. */
export function parseResponse(body: Uint8Array): Parsed | null {
  if (body.byteLength === 0 || body.byteLength > MAX_BODY_BYTES) return null;
  let doc: unknown;
  try {
    doc = JSON.parse(new TextDecoder().decode(body));
  } catch {
    return null;
  }
  if (!isObj(doc) || typeof doc['status'] !== 'string') return null;
  const cache = doc['cache'];
  if (
    !isObj(cache) ||
    !nonNegInt(cache['ttl_seconds']) ||
    !nonNegInt(cache['stale_if_error_seconds'])
  )
    return null;
  const ttlMs = cache['ttl_seconds'] * 1000;
  const staleMs = cache['stale_if_error_seconds'] * 1000;
  const promptKey = typeof doc['prompt_key'] === 'string' ? doc['prompt_key'] : null;
  const known = ['soft_update', 'force_update', 'maintenance'];
  if (!known.includes(doc['status'])) {
    return {
      status: 'ok',
      promptKey: null,
      title: null,
      message: null,
      repromptMs: 0,
      link: null,
      ttlMs,
      staleMs,
    };
  }
  const status = doc['status'] as Status;
  if (status === 'maintenance') {
    const m = doc['maintenance'];
    if (!isObj(m) || typeof m['title'] !== 'string' || typeof m['message'] !== 'string')
      return null;
    // A link with a scheme outside the allowed set is dropped; the maintenance decision stays.
    const l = m['link'];
    const link =
      isObj(l) &&
      typeof l['label'] === 'string' &&
      typeof l['url'] === 'string' &&
      schemeOk(l['url'])
        ? { label: l['label'], url: l['url'] }
        : null;
    return {
      status,
      promptKey,
      title: m['title'],
      message: m['message'],
      repromptMs: 0,
      link,
      ttlMs,
      staleMs,
    };
  }
  const u = doc['update'];
  if (
    !isObj(u) ||
    typeof u['title'] !== 'string' ||
    typeof u['message'] !== 'string' ||
    !schemeOk(u['store_url'])
  )
    return null;
  const reprompt = nonNegInt(u['reprompt_after_seconds']) ? u['reprompt_after_seconds'] * 1000 : 0;
  return {
    status,
    promptKey,
    title: u['title'],
    message: u['message'],
    repromptMs: reprompt,
    link: null,
    ttlMs,
    staleMs,
  };
}

/** The status an SDK must reach for a body served with HTTP 200, or `failure`. */
export function clientResult(body: Uint8Array): ClientResult {
  return parseResponse(body)?.status ?? 'failure';
}

function sameKey(a: RequestKey, b: RequestKey): boolean {
  return (
    a.app_key === b.app_key &&
    a.platform === b.platform &&
    a.version === b.version &&
    (a.build ?? null) === (b.build ?? null)
  );
}

function normalizeOsVersion(value: string | undefined): string | null {
  const trimmed = (value ?? '').trim().slice(0, 32);
  return trimmed === '' ? null : trimmed;
}

export interface ClientDeps {
  requestKey: RequestKey;
  osVersion?: string;
  clock: Clock;
  transport: Transport;
  storage: Storage;
  mutation?: Mutation;
}

export class ReferenceClient {
  private key: RequestKey;
  private last: Decision = {
    status: 'ok',
    source: 'fallback',
    shouldPrompt: false,
    promptKey: null,
    title: null,
    message: null,
  };

  constructor(private readonly deps: ClientDeps) {
    this.key = { ...deps.requestKey };
  }

  get current(): Decision {
    return this.last;
  }

  /** `check` event; `force` skips a fresh cache. `foreground` is `check()` without force. */
  async check(force = false): Promise<Decision> {
    this.last = await this.resolve(force);
    return this.last;
  }

  async versionChanged(version: string, build?: string): Promise<Decision> {
    const next: RequestKey = { ...this.key, version };
    if (build === undefined) delete next.build;
    else next.build = build;
    this.key = next;
    return this.check();
  }

  dismissSoft(): Decision {
    const now = this.deps.clock.now();
    const rec = this.load();
    if (rec && sameKey(rec.requestKey, this.key) && this.last.status === 'soft_update') {
      rec.dismissals[this.last.promptKey ?? ''] = now;
      this.deps.storage.save(JSON.stringify(rec));
      this.last = this.decide(rec, this.last.source, now);
    }
    return this.last;
  }

  private load(): CacheRecord | null {
    const blob = this.deps.storage.load();
    if (blob === null) return null;
    try {
      const rec = JSON.parse(blob) as CacheRecord;
      // A dismissal dated after now (clock moved back) is untrusted and deleted (D-67).
      if (!this.deps.mutation?.keepFutureDismissals) {
        const now = this.deps.clock.now();
        let pruned = false;
        for (const [key, at] of Object.entries(rec.dismissals)) {
          if (at > now) {
            delete rec.dismissals[key];
            pruned = true;
          }
        }
        if (pruned) this.deps.storage.save(JSON.stringify(rec));
      }
      return rec;
    } catch {
      return null;
    }
  }

  private decide(rec: CacheRecord, source: Source, now: number): Decision {
    const r = rec.response;
    let shouldPrompt = r.status !== 'ok';
    if (r.status === 'soft_update') {
      const at = rec.dismissals[r.promptKey ?? ''];
      shouldPrompt = at === undefined || now - at >= r.repromptMs;
    }
    return {
      status: r.status,
      source,
      shouldPrompt,
      promptKey: r.promptKey,
      title: r.title,
      message: r.message,
    };
  }

  private fallback(): Decision {
    return {
      status: 'ok',
      source: 'fallback',
      shouldPrompt: false,
      promptKey: null,
      title: null,
      message: null,
    };
  }

  private async resolve(force: boolean): Promise<Decision> {
    const { clock, storage, mutation } = this.deps;
    const now = clock.now();
    let rec = this.load();
    if (rec && !sameKey(rec.requestKey, this.key)) {
      rec = null;
      storage.clear();
    }
    const rolledBack = rec !== null && now < rec.fetchedAt && !mutation?.ignoreClockRollback;
    if (rec && !rolledBack && !force && now - rec.fetchedAt < rec.response.ttlMs) {
      return this.decide(rec, 'cache', now);
    }
    const fresh = await this.fetchWithRetry();
    if (fresh) {
      const next: CacheRecord = {
        requestKey: { ...this.key },
        response: fresh,
        fetchedAt: now,
        dismissals: rec?.dismissals ?? {},
      };
      storage.save(JSON.stringify(next));
      return this.decide(next, 'network', now);
    }
    if (rec && (rec.response.status === 'force_update' || rec.response.status === 'maintenance')) {
      // A record from the future (clock moved back) is not eligible as stale cache; it is cleared.
      if (rolledBack) {
        if (!mutation?.keepRolledBackRecord) storage.clear();
      } else {
        const age = now - rec.fetchedAt;
        const window = rec.response.ttlMs + rec.response.staleMs;
        if (mutation?.staleOffByOne ? age <= window : age < window) {
          return this.decide(rec, 'stale_cache', now);
        }
        storage.clear();
      }
    }
    return this.fallback();
  }

  private query(): Record<string, string> {
    const query: Record<string, string> = {
      platform: this.key.platform,
      version: this.key.version,
    };
    if (this.key.build !== undefined) query['build'] = this.key.build;
    const os = normalizeOsVersion(this.deps.osVersion);
    if (os !== null && !this.deps.mutation?.dropOsVersion) query['os_version'] = os;
    return query;
  }

  private async fetchWithRetry(): Promise<Parsed | null> {
    // One retry after RETRY_DELAY_MS on network error, timeout or 5xx; 4xx and 429 are not retried.
    for (let attempt = 0; attempt < 2; attempt += 1) {
      const result = await this.deps.transport.get({
        appKey: this.key.app_key,
        query: this.query(),
      });
      if (result.type === 'response') {
        if (result.status === 200) return parseResponse(result.body);
        const retriable =
          result.status >= 500 || (result.status === 429 && !!this.deps.mutation?.retryOn429);
        if (!retriable) return null;
      }
    }
    return null;
  }
}
