import type { LogLevel, Options } from './models';

export interface Clock {
  now(): number;
  /** Used only for the 500 ms retry backoff. */
  delay(ms: number): Promise<void>;
}

export interface TransportRequest {
  url: string;
  headers: Record<string, string>;
  timeoutMs: number;
}

export type TransportResult =
  | { type: 'response'; status: number; body: string }
  | { type: 'timeout' }
  | { type: 'network_error'; cause?: unknown };

export interface Transport {
  /** Never rejects for a failed request: failures are returned as results. */
  get(request: TransportRequest): Promise<TransportResult>;
}

export interface Storage {
  read(key: string): Promise<string | null>;
  write(key: string, value: string): Promise<void>;
  remove(key: string): Promise<void>;
}

export interface UrlOpener {
  open(url: string): Promise<boolean>;
}

/** The part of React Native `AppState` the SDK uses. */
export interface AppStateSource {
  currentState?: string | null;
  addEventListener(type: 'change', listener: (state: string) => void): { remove(): void };
}

/** What the adapters detect about the host app and device. */
export interface Environment {
  /** `ios`, `android`, or anything else for an unsupported platform. */
  platform: string;
  osVersion?: string;
  appVersion?: string;
  buildNumber?: string;
  locale?: string;
}

/** Replaceable parts of the SDK. Anything left out uses the runtime implementation. */
export interface Dependencies {
  clock?: Clock;
  transport?: Transport;
  storage?: Storage;
  urlOpener?: UrlOpener;
  appState?: AppStateSource;
  environment?: (options: Options) => Environment;
}

/** Logs by level and forwards errors to `onError`; never throws. */
export class Reporter {
  constructor(
    public level: LogLevel,
    private readonly onError?: (error: unknown) => void,
    private readonly sink: (level: LogLevel, message: string) => void = defaultSink,
  ) {}

  log(at: Exclude<LogLevel, 'none'>, message: string): void {
    if (this.level === 'none' || LEVELS[at] > LEVELS[this.level]) return;
    try {
      this.sink(at, `[versionfloor] ${message}`);
    } catch {
      // Logging never throws into host code.
    }
  }

  report(error: unknown): void {
    this.log('error', error instanceof Error ? error.message : String(error));
    if (!this.onError) return;
    try {
      this.onError(error);
    } catch {
      // A throwing host callback never reaches the SDK caller.
    }
  }
}

const LEVELS: Record<LogLevel, number> = { none: 0, error: 1, warning: 2, info: 3, debug: 4 };

function defaultSink(level: LogLevel, message: string): void {
  if (level === 'error') console.error(message);
  else if (level === 'warning') console.warn(message);
  else console.log(message);
}
