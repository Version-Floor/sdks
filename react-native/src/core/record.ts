import { MAX_BODY_BYTES } from '../version';
import type { Maintenance, MaintenanceLink, RequestKey, Status, Update } from './models';

const ALLOWED_SCHEMES = new Set(['https', 'itms-apps', 'market']);
const MAX_SECONDS = 3153600000; // 100 years, keeps millisecond math far from overflow
const SCHEME_PATTERN = /^([A-Za-z][A-Za-z0-9+.-]*):/;

type Obj = Record<string, unknown>;

function isObj(value: unknown): value is Obj {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/** True when the string starts with an allowed scheme (the 06 section 4 rule). */
export function hasAllowedScheme(url: unknown): url is string {
  if (typeof url !== 'string') return false;
  const match = SCHEME_PATTERN.exec(url);
  return match !== null && ALLOWED_SCHEMES.has((match[1] ?? '').toLowerCase());
}

/** A validated decision response, in the shape the cache stores. */
export interface ParsedResponse {
  status: Status;
  ttlSeconds: number;
  staleIfErrorSeconds: number;
  revision?: number;
  ruleId?: string;
  promptKey: string;
  update?: Update;
  maintenance?: Maintenance;
}

const WIRE_STATUS: Record<Status, string> = {
  ok: 'ok',
  softUpdate: 'soft_update',
  forceUpdate: 'force_update',
  maintenance: 'maintenance',
};

function str(v: unknown): string | undefined {
  return typeof v === 'string' ? v : undefined;
}

function int(v: unknown): number | undefined {
  return typeof v === 'number' && Number.isInteger(v) ? v : undefined;
}

function seconds(v: unknown): number | undefined {
  const n = int(v);
  if (n === undefined || n < 0) return undefined;
  return Math.min(n, MAX_SECONDS);
}

function utf8Length(text: string): number {
  let bytes = 0;
  for (let i = 0; i < text.length; i += 1) {
    const c = text.charCodeAt(i);
    if (c < 0x80) bytes += 1;
    else if (c < 0x800) bytes += 2;
    else if (c >= 0xd800 && c <= 0xdbff) {
      bytes += 4;
      i += 1;
    } else bytes += 3;
  }
  return bytes;
}

function parseDate(v: unknown): Date | undefined {
  if (typeof v !== 'string') return undefined;
  const d = new Date(v);
  return Number.isNaN(d.getTime()) ? undefined : d;
}

function parseLink(v: unknown): MaintenanceLink | undefined {
  if (!isObj(v)) return undefined;
  const label = v['label'];
  const url = v['url'];
  if (typeof label !== 'string' || !hasAllowedScheme(url)) return undefined;
  return { label, url };
}

function withDefined<T extends object>(value: T): T {
  return Object.fromEntries(Object.entries(value).filter(([, v]) => v !== undefined)) as T;
}

/** Validates a decoded document; null means the response is invalid. */
export function parseDocument(doc: unknown): ParsedResponse | null {
  if (!isObj(doc)) return null;
  const status = doc['status'];
  if (typeof status !== 'string') return null;
  const cache = doc['cache'];
  if (!isObj(cache)) return null;
  const ttlSeconds = seconds(cache['ttl_seconds']);
  const staleIfErrorSeconds = seconds(cache['stale_if_error_seconds']);
  if (ttlSeconds === undefined || staleIfErrorSeconds === undefined) return null;
  const common = {
    ttlSeconds,
    staleIfErrorSeconds,
    revision: int(doc['revision']),
    ruleId: str(doc['rule_id']),
  };

  if (status === 'soft_update' || status === 'force_update') {
    const u = doc['update'];
    if (!isObj(u)) return null;
    const title = u['title'];
    const message = u['message'];
    const storeUrl = u['store_url'];
    if (typeof title !== 'string' || typeof message !== 'string' || !hasAllowedScheme(storeUrl)) {
      return null;
    }
    return withDefined({
      ...common,
      status: status === 'soft_update' ? ('softUpdate' as const) : ('forceUpdate' as const),
      promptKey: str(doc['prompt_key']) ?? '',
      update: withDefined({
        storeUrl,
        title,
        message,
        latestVersion: str(u['latest_version']),
        primaryLabel: str(u['primary_label']),
        secondaryLabel: str(u['secondary_label']),
        repromptAfterSeconds: seconds(u['reprompt_after_seconds']),
      }),
    });
  }
  if (status === 'maintenance') {
    const m = doc['maintenance'];
    if (!isObj(m)) return null;
    const title = m['title'];
    const message = m['message'];
    if (typeof title !== 'string' || typeof message !== 'string') return null;
    return withDefined({
      ...common,
      status: 'maintenance' as const,
      promptKey: str(doc['prompt_key']) ?? '',
      maintenance: withDefined({
        title,
        message,
        endsAt: parseDate(m['ends_at']),
        link: parseLink(m['link']),
      }),
    });
  }
  return withDefined({ ...common, status: 'ok' as const, promptKey: '' });
}

/** Body rules of the contract kit: 1 to 65,536 bytes of JSON. */
export function parseBody(body: string): ParsedResponse | null {
  if (body.length === 0 || utf8Length(body) > MAX_BODY_BYTES) return null;
  try {
    return parseDocument(JSON.parse(body));
  } catch {
    return null;
  }
}

export function storageKeyFor(appKey: string): string {
  return `versionfloor.v1.${appKey}`;
}

/** The persisted blob: request key, last response, fetch time and dismissals. */
export interface CacheRecord {
  key: RequestKey;
  /** Absent after a failed check cleared the response but kept the dismissals. */
  response?: ParsedResponse;
  fetchedAt: number;
  dismissals: Record<string, number>;
}

function encodeResponse(r: ParsedResponse): Obj {
  return {
    status: WIRE_STATUS[r.status],
    revision: r.revision ?? null,
    rule_id: r.ruleId ?? null,
    prompt_key: r.promptKey,
    update: r.update
      ? {
          store_url: r.update.storeUrl,
          title: r.update.title,
          message: r.update.message,
          latest_version: r.update.latestVersion ?? null,
          primary_label: r.update.primaryLabel ?? null,
          secondary_label: r.update.secondaryLabel ?? null,
          reprompt_after_seconds: r.update.repromptAfterSeconds ?? null,
        }
      : null,
    maintenance: r.maintenance
      ? {
          title: r.maintenance.title,
          message: r.maintenance.message,
          ends_at: r.maintenance.endsAt ? r.maintenance.endsAt.toISOString() : null,
          link: r.maintenance.link
            ? { label: r.maintenance.link.label, url: r.maintenance.link.url }
            : null,
        }
      : null,
    cache: { ttl_seconds: r.ttlSeconds, stale_if_error_seconds: r.staleIfErrorSeconds },
  };
}

export function encodeRecord(rec: CacheRecord): string {
  return JSON.stringify({
    v: 1,
    key: {
      app_key: rec.key.appKey,
      platform: rec.key.platform,
      version: rec.key.version,
      ...(rec.key.build === undefined ? {} : { build: rec.key.build }),
    },
    fetched_at: rec.fetchedAt,
    response: rec.response ? encodeResponse(rec.response) : null,
    dismissals: rec.dismissals,
  });
}

/** A corrupt or unreadable blob counts as no record. */
export function decodeRecord(blob: string | null): CacheRecord | null {
  if (blob === null) return null;
  try {
    const doc: unknown = JSON.parse(blob);
    if (!isObj(doc) || doc['v'] !== 1) return null;
    const k = doc['key'];
    if (!isObj(k)) return null;
    const appKey = k['app_key'];
    const platform = k['platform'];
    const version = k['version'];
    const build = k['build'];
    if (typeof appKey !== 'string' || typeof platform !== 'string' || typeof version !== 'string') {
      return null;
    }
    if (build !== undefined && build !== null && typeof build !== 'string') return null;
    const fetchedAt = doc['fetched_at'];
    if (typeof fetchedAt !== 'number' || !Number.isInteger(fetchedAt)) return null;
    const rawResponse = doc['response'];
    const response =
      rawResponse === null || rawResponse === undefined ? undefined : parseDocument(rawResponse);
    if (rawResponse !== null && rawResponse !== undefined && !response) return null;
    const rawDismissals = doc['dismissals'];
    if (!isObj(rawDismissals)) return null;
    const dismissals: Record<string, number> = {};
    for (const [promptKey, at] of Object.entries(rawDismissals)) {
      if (typeof at !== 'number' || !Number.isInteger(at)) return null;
      dismissals[promptKey] = at;
    }
    const key: RequestKey = { appKey, platform, version };
    if (typeof build === 'string') key.build = build;
    const rec: CacheRecord = { key, fetchedAt, dismissals };
    if (response) rec.response = response;
    return rec;
  } catch {
    return null;
  }
}

export function sameKey(a: RequestKey, b: RequestKey): boolean {
  return (
    a.appKey === b.appKey &&
    a.platform === b.platform &&
    a.version === b.version &&
    (a.build ?? null) === (b.build ?? null)
  );
}
