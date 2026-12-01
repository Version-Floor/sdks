import { SDK_VERSION } from '../version';
import type { Clock, Transport, TransportRequest, TransportResult } from './interfaces';
import { VersionFloorError, type RequestKey } from './models';
import { parseBody, type ParsedResponse } from './record';

const RETRY_DELAY_MS = 500;
const MAX_OS_VERSION_LENGTH = 32;

/** Outcome of one fetch: a valid response, or the error that ended it. */
export type FetchOutcome =
  | { response: ParsedResponse; error?: undefined }
  | { response?: undefined; error: unknown };

/** Trims, cuts to 32 characters and omits an empty or non-string value (06 section 4). */
export function normalizeOsVersion(raw: unknown): string | undefined {
  if (typeof raw !== 'string') return undefined;
  let value = raw.trim();
  if (value.length > MAX_OS_VERSION_LENGTH) {
    value = value.slice(0, MAX_OS_VERSION_LENGTH);
    const last = value.charCodeAt(value.length - 1);
    if (last >= 0xd800 && last <= 0xdbff) value = value.slice(0, -1);
  }
  return value === '' ? undefined : value;
}

/** One GET with one retry; no caching and no policy. */
export class DecisionClient {
  constructor(
    private readonly transport: Transport,
    private readonly clock: Clock,
    private readonly baseUrl: string,
    private readonly timeoutMs: number,
  ) {}

  buildUrl(key: RequestKey, locale?: string, osVersion?: string): string {
    const query: [string, string][] = [
      ['platform', key.platform],
      ['version', key.version],
    ];
    if (key.build !== undefined && key.build !== '') query.push(['build', key.build]);
    if (locale !== undefined && locale !== '') query.push(['locale', locale]);
    const os = normalizeOsVersion(osVersion);
    if (os !== undefined) query.push(['os_version', os]);
    const base = this.baseUrl.endsWith('/') ? this.baseUrl.slice(0, -1) : this.baseUrl;
    const qs = query.map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(v)}`).join('&');
    return `${base}/v1/apps/${encodeURIComponent(key.appKey)}/decision?${qs}`;
  }

  async fetch(key: RequestKey, locale?: string, osVersion?: string): Promise<FetchOutcome> {
    let request: TransportRequest;
    try {
      request = {
        url: this.buildUrl(key, locale, osVersion),
        headers: { 'X-VersionFloor-SDK': `react-native/${SDK_VERSION}` },
        timeoutMs: this.timeoutMs,
      };
    } catch (e) {
      return { error: new VersionFloorError('Invalid base URL or request', e) };
    }

    let error: unknown = new VersionFloorError('No attempt was made');
    for (let attempt = 0; attempt < 2; attempt += 1) {
      if (attempt === 1) await this.clock.delay(RETRY_DELAY_MS);
      let result: TransportResult;
      try {
        result = await this.transport.get(request);
      } catch (e) {
        result = { type: 'network_error', cause: e };
      }
      if (result.type === 'response') {
        if (result.status === 200) {
          const parsed = parseBody(result.body);
          if (parsed) return { response: parsed };
          return { error: new VersionFloorError('Invalid decision response') };
        }
        error = new VersionFloorError(`HTTP ${result.status}`);
        if (result.status < 500) return { error };
      } else if (result.type === 'timeout') {
        error = new VersionFloorError('Request timed out');
      } else {
        error = new VersionFloorError('Network error', result.cause);
      }
    }
    return { error };
  }
}
