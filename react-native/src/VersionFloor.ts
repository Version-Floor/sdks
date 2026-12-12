import { appStateSource, linkingOpener } from './adapters/platform';
import { resolveEnvironment } from './adapters/resolve';
import { FetchTransport, systemClock } from './adapters/runtime';
import { LazyStorage, resolveStorage } from './adapters/storage';
import { DecisionClient } from './core/client';
import { Reporter, type AppStateSource, type Dependencies, type UrlOpener } from './core/interfaces';
import {
  FALLBACK_DECISION,
  VersionFloorError,
  type CheckOptions,
  type Decision,
  type Options,
} from './core/models';
import { hasAllowedScheme } from './core/record';
import { StateMachine } from './core/stateMachine';
import { DEFAULT_BASE_URL } from './version';

const DEFAULT_TIMEOUT_MS = 5000;

class Core {
  private machine: StateMachine | undefined;
  private reporter = new Reporter('warning');
  private options: Options = {};
  private deps: Dependencies = {};
  private prepared: Promise<void> | undefined;
  private readonly listeners = new Set<(decision: Decision) => void>();
  private unsubscribeMachine: (() => void) | undefined;
  private current: Decision = FALLBACK_DECISION;
  private foreground: { remove(): void } | undefined;
  private resolved = false;
  private attempted = false;

  /** True once configure ran, even when it failed, so callers do not retry it. */
  get isConfigured(): boolean {
    return this.attempted;
  }

  get firstResolved(): boolean {
    return this.resolved;
  }

  configure(appKey: string, options: Options = {}, deps: Dependencies = {}): void {
    if (this.machine) {
      this.reporter.log('warning', 'configure() was already called; ignoring this call');
      return;
    }
    this.attempted = true;
    try {
      this.options = options;
      this.deps = deps;
      this.reporter = new Reporter(options.logLevel ?? 'warning', options.onError);
      const clock = deps.clock ?? systemClock;
      const reporter = this.reporter;
      const machine = new StateMachine({
        appKey,
        clock,
        storage: deps.storage ?? new LazyStorage(() => resolveStorage(reporter)),
        client: new DecisionClient(
          deps.transport ?? new FetchTransport(),
          clock,
          options.baseUrl === undefined || options.baseUrl === '' ? DEFAULT_BASE_URL : options.baseUrl,
          options.requestTimeout ?? DEFAULT_TIMEOUT_MS,
        ),
        reporter,
        enabled: options.enabled ?? true,
      });
      this.unsubscribeMachine = machine.subscribe((decision) => {
        this.current = decision;
        this.resolved = true;
        this.emit(decision);
      });
      this.machine = machine;
      this.current = FALLBACK_DECISION;
      this.resolved = false;
      this.listenForeground(deps.appState);
      if (options.autoCheck ?? true) {
        void Promise.resolve().then(() => this.check());
      }
    } catch (e) {
      this.reporter.report(e);
    }
  }

  /** Tests only: forgets the configuration. */
  resetForTesting(): void {
    this.unsubscribeMachine?.();
    this.unsubscribeMachine = undefined;
    this.foreground?.remove();
    this.foreground = undefined;
    this.resolved = false;
    this.attempted = false;
    this.machine = undefined;
    this.prepared = undefined;
    this.current = FALLBACK_DECISION;
    this.options = {};
    this.deps = {};
    this.listeners.clear();
    this.reporter = new Reporter('warning');
  }

  /** One check per transition to the foreground, like the lifecycle listener of the Flutter SDK. */
  private listenForeground(source: AppStateSource | undefined): void {
    if (!source) return;
    try {
      let last = source.currentState ?? 'active';
      this.foreground = source.addEventListener('change', (state) => {
        const resumed = state === 'active' && last !== 'active';
        last = state;
        if (resumed) void this.check();
      });
    } catch (e) {
      this.reporter.report(e);
    }
  }

  async check(options: CheckOptions = {}): Promise<Decision> {
    const machine = this.machine;
    if (!machine) {
      this.reporter.log('warning', 'check() called before configure()');
      return FALLBACK_DECISION;
    }
    try {
      await this.prepare(machine);
      return await machine.check(options.force ?? false);
    } catch (e) {
      this.reporter.report(e);
      return FALLBACK_DECISION;
    }
  }

  getDecision(): Decision {
    return this.current;
  }

  subscribe(listener: (decision: Decision) => void): () => void {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }

  get holdUntilFirstDecision(): boolean {
    return this.options.holdUntilFirstDecision ?? false;
  }

  get cacheTtlSeconds(): number | undefined {
    return this.machine?.ttlSeconds;
  }

  async openStore(): Promise<boolean> {
    const update = this.current.update;
    return update ? this.open(update.storeUrl) : false;
  }

  async openMaintenanceLink(): Promise<boolean> {
    const link = this.current.maintenance?.link;
    return link ? this.open(link.url) : false;
  }

  async dismissSoftUpdate(): Promise<void> {
    await this.machine?.dismissSoft();
  }

  /** Deletes the persisted record including dismissals. The next check fetches. */
  async reset(): Promise<void> {
    await this.machine?.reset();
  }

  private emit(decision: Decision): void {
    for (const listener of [...this.listeners]) {
      try {
        listener(decision);
      } catch (e) {
        this.reporter.report(e);
      }
    }
  }

  private async open(url: string): Promise<boolean> {
    try {
      if (!hasAllowedScheme(url)) {
        this.reporter.report(new VersionFloorError('Refused to open a URL with a disallowed scheme'));
        return false;
      }
      const opener: UrlOpener | undefined = this.deps.urlOpener;
      if (!opener) {
        this.reporter.log('warning', 'No URL opener is available; nothing was opened');
        return false;
      }
      return await opener.open(url);
    } catch (e) {
      this.reporter.report(e);
      return false;
    }
  }

  /** Detects platform, version, build, locale and OS version once; retried after a failure. */
  private prepare(machine: StateMachine): Promise<void> {
    this.prepared ??= Promise.resolve()
      .then(() => {
        this.detect(machine);
      })
      .catch((e: unknown) => {
        this.prepared = undefined;
        this.reporter.report(e);
      });
    return this.prepared;
  }

  private detect(machine: StateMachine): void {
    const env = this.deps.environment ? this.deps.environment(this.options) : resolveEnvironment(this.options);
    if (env.platform !== 'ios' && env.platform !== 'android') {
      this.reporter.log('info', 'Unsupported platform; the SDK stays at ok');
      return;
    }
    const version = this.options.appVersion ?? env.appVersion;
    if (version === undefined || version === '') {
      throw new VersionFloorError('App version is unknown; pass the appVersion option');
    }
    const build = this.options.buildNumber ?? env.buildNumber;
    machine.locale = this.options.locale ?? env.locale;
    machine.osVersion = env.osVersion;
    machine.requestKey = {
      appKey: machine.appKey,
      platform: env.platform,
      version,
      ...(build === undefined || build === '' ? {} : { build }),
    };
  }
}

const core = new Core();

/** Entry point of the SDK. Public methods never throw or reject. */
export const VersionFloor = {
  /** Call once at app start. A second call is ignored and logged. No IO before it returns. */
  configure(appKey: string, options?: Options): void {
    core.configure(appKey, options, { urlOpener: linkingOpener, appState: appStateSource() });
  },
  check(options?: CheckOptions): Promise<Decision> {
    return core.check(options);
  },
  getDecision(): Decision {
    return core.getDecision();
  },
  subscribe(listener: (decision: Decision) => void): () => void {
    return core.subscribe(listener);
  },
  openStore(): Promise<boolean> {
    return core.openStore();
  },
  dismissSoftUpdate(): Promise<void> {
    return core.dismissSoftUpdate();
  },
  openMaintenanceLink(): Promise<boolean> {
    return core.openMaintenanceLink();
  },
  reset(): Promise<void> {
    return core.reset();
  },
};

/** @internal Tests and the provider wiring only; not part of the public surface. */
export const internals = {
  configureWith(appKey: string, options: Options, deps: Dependencies): void {
    core.configure(appKey, options, deps);
  },
  resetForTesting(): void {
    core.resetForTesting();
  },
  isConfigured(): boolean {
    return core.isConfigured;
  },
  /** True once the first check has finished, whatever its outcome. */
  firstResolved(): boolean {
    return core.firstResolved;
  },
  /** Whether the provider should hold host content until the first decision. */
  holdUntilFirstDecision(): boolean {
    return core.holdUntilFirstDecision;
  },
  /** TTL of the last response in the decision; undefined before the first one. */
  cacheTtlSeconds(): number | undefined {
    return core.cacheTtlSeconds;
  },
};
