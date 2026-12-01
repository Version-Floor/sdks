export type Status = 'ok' | 'softUpdate' | 'forceUpdate' | 'maintenance';
export type Source = 'network' | 'cache' | 'staleCache' | 'fallback';
export type LogLevel = 'none' | 'error' | 'warning' | 'info' | 'debug';

export interface Update {
  storeUrl: string;
  title: string;
  message: string;
  latestVersion?: string;
  primaryLabel?: string;
  secondaryLabel?: string;
  repromptAfterSeconds?: number;
}

export interface MaintenanceLink {
  label: string;
  url: string;
}

export interface Maintenance {
  title: string;
  message: string;
  endsAt?: Date;
  link?: MaintenanceLink;
}

export interface Decision {
  status: Status;
  source: Source;
  shouldPrompt: boolean;
  update?: Update;
  maintenance?: Maintenance;
  revision?: number;
  ruleId?: string;
  fetchedAt?: Date;
}

/** The ten options of 06 section 3. */
export interface Options {
  baseUrl?: string;
  appVersion?: string;
  buildNumber?: string;
  locale?: string;
  /** Milliseconds. */
  requestTimeout?: number;
  autoCheck?: boolean;
  enabled?: boolean;
  /** Stored here and honored by the provider component. */
  holdUntilFirstDecision?: boolean;
  logLevel?: LogLevel;
  onError?: (error: unknown) => void;
}

export interface CheckOptions {
  force?: boolean;
}

/** The persisted identity of a request. `os_version` and `locale` are not part of it. */
export interface RequestKey {
  appKey: string;
  platform: string;
  version: string;
  build?: string;
}

export const FALLBACK_DECISION: Decision = Object.freeze({
  status: 'ok',
  source: 'fallback',
  shouldPrompt: false,
});

/** Error passed to `onError` when a check fails for a reason that is not an exception. */
export class VersionFloorError extends Error {
  readonly cause?: unknown;

  constructor(message: string, cause?: unknown) {
    super(message);
    this.name = 'VersionFloorError';
    this.cause = cause;
  }
}
