import { DecisionClient } from './client';
import { Reporter, type Clock, type Storage } from './interfaces';
import { FALLBACK_DECISION, VersionFloorError, type Decision, type RequestKey, type Source } from './models';
import {
  decodeRecord,
  encodeRecord,
  sameKey,
  storageKeyFor,
  type CacheRecord,
} from './record';

type Listener = (decision: Decision) => void;

export interface StateMachineInit {
  appKey: string;
  clock: Clock;
  storage: Storage;
  client: DecisionClient;
  reporter: Reporter;
  enabled: boolean;
  requestKey?: RequestKey;
  locale?: string;
  osVersion?: string;
}

/** The client state machine of 06 section 4, behind injectable clock, transport and storage. */
export class StateMachine {
  readonly appKey: string;
  /** Undefined means no IO: unsupported platform or detection failed. */
  requestKey: RequestKey | undefined;
  locale: string | undefined;
  osVersion: string | undefined;
  /** `cache.ttl_seconds` of the last response behind the decision. */
  ttlSeconds: number | undefined;

  private readonly clock: Clock;
  private readonly storage: Storage;
  private readonly client: DecisionClient;
  private readonly reporter: Reporter;
  private readonly enabled: boolean;
  private current: Decision = FALLBACK_DECISION;
  private readonly listeners = new Set<Listener>();
  private inFlight: Promise<Decision> | null = null;
  private inFlightForced = false;
  private tail: Promise<unknown> = Promise.resolve();
  private generation = 0;

  constructor(init: StateMachineInit) {
    this.appKey = init.appKey;
    this.clock = init.clock;
    this.storage = init.storage;
    this.client = init.client;
    this.reporter = init.reporter;
    this.enabled = init.enabled;
    this.requestKey = init.requestKey;
    this.locale = init.locale;
    this.osVersion = init.osVersion;
  }

  get decision(): Decision {
    return this.current;
  }

  subscribe(listener: Listener): () => void {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }

  private get storageKey(): string {
    return storageKeyFor(this.appKey);
  }

  /** Concurrent calls share one request. A forced call joining a check answered from cache runs its own forced check. Never rejects. */
  check(force = false): Promise<Decision> {
    if (this.inFlight) {
      if (!force || this.inFlightForced) return this.inFlight;
      const gen = this.generation;
      return this.inFlight.then((d) => (d.source === 'cache' && gen === this.generation ? this.check(true) : d));
    }
    this.inFlightForced = force;
    const run: Promise<Decision> = this.run(force).finally(() => {
      if (this.inFlight === run) this.inFlight = null;
    });
    this.inFlight = run;
    return run;
  }

  /** Records a dismissal for the current soft update; changes nothing otherwise. */
  async dismissSoft(): Promise<Decision> {
    const gen = this.generation;
    try {
      return await this.locked(async () => {
        const current = this.current;
        const key = this.requestKey;
        if (gen !== this.generation || current.status !== 'softUpdate' || !key) return current;
        const rec = await this.load(key);
        const response = rec?.response;
        if (gen !== this.generation || !rec || response?.status !== 'softUpdate') {
          return this.current;
        }
        const now = this.clock.now();
        rec.dismissals[response.promptKey] = now;
        await this.save(rec);
        return this.emit(this.decide(rec, current.source, now), gen);
      });
    } catch (e) {
      this.reporter.report(e);
      return this.current;
    }
  }

  /** Deletes the record and its dismissals; starts no request. */
  async reset(): Promise<void> {
    this.generation += 1;
    this.inFlight = null;
    this.setDecision(FALLBACK_DECISION);
    try {
      await this.locked(() => this.storage.remove(this.storageKey));
    } catch (e) {
      this.reporter.report(e);
    }
  }

  private async run(force: boolean): Promise<Decision> {
    const gen = this.generation;
    try {
      const key = this.requestKey;
      if (!this.enabled || !key) return this.emit(FALLBACK_DECISION, gen);

      const rec = await this.locked(() => this.load(key, true));
      const now = this.clock.now();
      const cachedResponse = rec?.response;
      if (
        rec &&
        cachedResponse &&
        !force &&
        now >= rec.fetchedAt &&
        now - rec.fetchedAt < cachedResponse.ttlSeconds * 1000
      ) {
        return this.emit(this.decide(rec, 'cache', now), gen);
      }

      const outcome = await this.client.fetch(key, this.locale, this.osVersion);
      const fresh = outcome.response;
      if (fresh) {
        return await this.locked(async () => {
          if (gen !== this.generation) return this.current;
          const latest = await this.load(key);
          const next: CacheRecord = {
            key,
            response: fresh,
            fetchedAt: now,
            dismissals: latest?.dismissals ?? {},
          };
          await this.save(next);
          return this.emit(this.decide(next, 'network', now), gen);
        });
      }

      if (gen !== this.generation) return this.current;
      this.reporter.report(outcome.error ?? new VersionFloorError('Check failed'));
      return await this.locked(async () => {
        if (gen !== this.generation) return this.current;
        const latest = await this.load(key);
        const cached = latest?.response;
        const blocking = cached?.status === 'forceUpdate' || cached?.status === 'maintenance';
        if (latest && cached && blocking) {
          const rolledBack = now < latest.fetchedAt;
          const window = (cached.ttlSeconds + cached.staleIfErrorSeconds) * 1000;
          if (!rolledBack && now - latest.fetchedAt < window) {
            return this.emit(this.decide(latest, 'staleCache', now), gen);
          }
          await this.clearResponse(latest);
        }
        return this.emit(FALLBACK_DECISION, gen);
      });
    } catch (e) {
      this.reporter.report(e);
      return gen === this.generation ? this.emit(FALLBACK_DECISION, gen) : this.current;
    }
  }

  private emit(value: Decision, gen: number): Decision {
    if (gen !== this.generation) return this.current;
    this.setDecision(value);
    return value;
  }

  private setDecision(value: Decision): void {
    this.current = value;
    for (const listener of [...this.listeners]) {
      try {
        listener(value);
      } catch (e) {
        this.reporter.report(e);
      }
    }
  }

  private decide(rec: CacheRecord, source: Source, now: number): Decision {
    const r = rec.response;
    if (!r) return FALLBACK_DECISION;
    this.ttlSeconds = r.ttlSeconds;
    let shouldPrompt = r.status !== 'ok';
    if (r.status === 'softUpdate') {
      const at = rec.dismissals[r.promptKey];
      const repromptMs = (r.update?.repromptAfterSeconds ?? 0) * 1000;
      shouldPrompt = at === undefined || now - at >= repromptMs;
    }
    const decision: Decision = { status: r.status, source, shouldPrompt };
    if (r.update) decision.update = r.update;
    if (r.maintenance) decision.maintenance = r.maintenance;
    if (r.revision !== undefined) decision.revision = r.revision;
    if (r.ruleId !== undefined) decision.ruleId = r.ruleId;
    decision.fetchedAt = new Date(rec.fetchedAt);
    return decision;
  }

  /** Reads the record for `key`. A record of another key is dropped, and cleared when asked. */
  private async load(key: RequestKey, clearMismatch = false): Promise<CacheRecord | null> {
    try {
      const rec = decodeRecord(await this.storage.read(this.storageKey));
      if (!rec) return null;
      if (!sameKey(rec.key, key)) {
        if (clearMismatch) await this.storage.remove(this.storageKey);
        return null;
      }
      // A dismissal dated after now (clock moved back) is untrusted and deleted (D-67).
      const now = this.clock.now();
      const kept = Object.entries(rec.dismissals).filter(([, at]) => at <= now);
      if (kept.length !== Object.keys(rec.dismissals).length) {
        rec.dismissals = Object.fromEntries(kept);
        await this.save(rec);
      }
      return rec;
    } catch (e) {
      this.reporter.report(e);
      return null;
    }
  }

  private async save(rec: CacheRecord): Promise<void> {
    try {
      await this.storage.write(this.storageKey, encodeRecord(rec));
    } catch (e) {
      this.reporter.report(e);
    }
  }

  /** Drops the cached response and keeps the dismissals. */
  private async clearResponse(rec: CacheRecord): Promise<void> {
    try {
      if (Object.keys(rec.dismissals).length === 0) {
        await this.storage.remove(this.storageKey);
        return;
      }
      await this.storage.write(
        this.storageKey,
        encodeRecord({ key: rec.key, fetchedAt: 0, dismissals: rec.dismissals }),
      );
    } catch (e) {
      this.reporter.report(e);
    }
  }

  private locked<T>(action: () => Promise<T>): Promise<T> {
    const run = this.tail.then(action);
    this.tail = run.then(
      () => undefined,
      () => undefined,
    );
    return run;
  }
}
