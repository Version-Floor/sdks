import { MemoryStorage } from '../src/adapters/storage';
import type {
  Dependencies,
  Environment,
  Storage,
  Transport,
  TransportResult,
} from '../src/core/interfaces';
import type { Decision } from '../src/core/models';
import { storageKeyFor } from '../src/core/record';
import { VersionFloor, internals } from '../src/VersionFloor';
import { DEFAULT_BASE_URL } from '../src/version';
import { APP_KEY, ScriptedTransport, VirtualClock, ok } from './support/fakes';

const ENV: Environment = {
  platform: 'ios',
  osVersion: '17.4',
  appVersion: '1.0.0',
  buildNumber: '7',
  locale: 'en-US',
};

function setup(options: object = {}, extra: Dependencies = {}, env: Environment = ENV) {
  const clock = new VirtualClock();
  const transport = new ScriptedTransport();
  const storage = new MemoryStorage();
  const errors: unknown[] = [];
  internals.configureWith(
    APP_KEY,
    { autoCheck: false, logLevel: 'none', onError: (e) => errors.push(e), ...options },
    { clock, transport, storage, environment: () => env, ...extra },
  );
  return { clock, transport, storage, errors };
}

afterEach(() => {
  internals.resetForTesting();
  jest.restoreAllMocks();
});

describe('configure', () => {
  it('does no IO and starts with ok and fallback', () => {
    const read = jest.fn(() => Promise.resolve(null));
    const storage: Storage = {
      read,
      write: () => Promise.resolve(),
      remove: () => Promise.resolve(),
    };
    const { transport } = setup({ autoCheck: true }, { storage });
    expect(transport.requests).toHaveLength(0);
    expect(read).not.toHaveBeenCalled();
    expect(VersionFloor.getDecision()).toMatchObject({ status: 'ok', source: 'fallback' });
  });

  it('starts one check without blocking when autoCheck is on', async () => {
    const { transport } = setup({ autoCheck: true });
    transport.script = [ok(200, 'force_update.json')];
    await new Promise((r) => setTimeout(r, 20));
    expect(transport.requests).toHaveLength(1);
    expect(VersionFloor.getDecision().status).toBe('forceUpdate');
  });

  it('ignores and logs a second call', async () => {
    const warn = jest.spyOn(console, 'warn').mockImplementation(() => undefined);
    setup({ logLevel: 'warning' });
    VersionFloor.configure('vf_pub_zzzzzzzzzzzzzzzzzzzzzzzz', { autoCheck: false });
    expect(warn).toHaveBeenCalledTimes(1);
  });
});

describe('check', () => {
  it('shares one request between concurrent calls', async () => {
    const { transport } = setup();
    transport.script = [ok()];
    const [a, b] = await Promise.all([VersionFloor.check(), VersionFloor.check({ force: true })]);
    expect(transport.requests).toHaveLength(1);
    expect(a).toBe(b);
  });

  it('runs a forced check that joined a check answered from cache', async () => {
    const { transport } = setup();
    transport.script = [ok()];
    await VersionFloor.check();
    transport.script = [ok(200, 'force_update.json')];
    const [, forced] = await Promise.all([VersionFloor.check(), VersionFloor.check({ force: true })]);
    expect(transport.requests).toHaveLength(2);
    expect([forced.status, forced.source]).toEqual(['forceUpdate', 'network']);
  });

  it('notifies subscribers until they unsubscribe', async () => {
    const { transport } = setup();
    const seen: Decision[] = [];
    const off = VersionFloor.subscribe((d) => seen.push(d));
    transport.script = [ok(200, 'soft_update.json')];
    await VersionFloor.check();
    expect(seen.map((d) => d.status)).toEqual(['softUpdate']);
    off();
    await VersionFloor.check({ force: true });
    expect(seen).toHaveLength(1);
  });

  it('sends os_version on iOS and Android, cut at 32 characters', async () => {
    for (const [osVersion, expected] of [
      ['17.4', '17.4'],
      ['14', '14'],
      ['y'.repeat(40), 'y'.repeat(32)],
    ] as const) {
      const { transport } = setup({}, {}, { ...ENV, osVersion });
      transport.script = [ok()];
      await VersionFloor.check();
      expect(new URL(transport.requests[0]!.url).searchParams.get('os_version')).toBe(expected);
      internals.resetForTesting();
    }
  });

  it('omits os_version when missing', async () => {
    const { transport } = setup({}, {}, { platform: 'ios', appVersion: '1.0.0' });
    transport.script = [ok()];
    await VersionFloor.check();
    expect(new URL(transport.requests[0]!.url).searchParams.has('os_version')).toBe(false);
  });

  it('stays ok without IO when disabled, on an unsupported platform or without a version', async () => {
    for (const [options, env] of [
      [{ enabled: false }, ENV],
      [{}, { ...ENV, platform: 'web' }],
      [{}, { platform: 'ios' }],
    ] as const) {
      const { transport, storage } = setup(options, {}, env);
      expect(await VersionFloor.check()).toMatchObject({ status: 'ok', source: 'fallback' });
      expect(transport.requests).toHaveLength(0);
      expect(storage.data.size).toBe(0);
      internals.resetForTesting();
    }
  });

  it('uses the appVersion and buildNumber options over detection', async () => {
    const { transport } = setup({ appVersion: '5.5.5', buildNumber: '99', locale: 'fr' });
    transport.script = [ok()];
    await VersionFloor.check();
    const q = new URL(transport.requests[0]!.url).searchParams;
    expect([q.get('version'), q.get('build'), q.get('locale')]).toEqual(['5.5.5', '99', 'fr']);
  });
});

describe('actions', () => {
  it('reset deletes the record, sets ok, starts no request, and the next check fetches', async () => {
    const { transport, storage } = setup();
    transport.script = [ok(200, 'force_update.json')];
    await VersionFloor.check();
    expect(storage.data.has(storageKeyFor(APP_KEY))).toBe(true);
    await VersionFloor.reset();
    expect(storage.data.size).toBe(0);
    expect(VersionFloor.getDecision()).toMatchObject({ status: 'ok', source: 'fallback' });
    expect(transport.requests).toHaveLength(1);
    transport.script = [ok(200, 'force_update.json')];
    expect((await VersionFloor.check()).source).toBe('network');
    expect(transport.requests).toHaveLength(2);
  });

  it('reset during an in-flight check: the next check fetches and the stale result is dropped', async () => {
    const pending: ((r: TransportResult) => void)[] = [];
    const transport: Transport = {
      get: () => new Promise<TransportResult>((resolve) => pending.push(resolve)),
    };
    const { storage } = setup({}, { transport });
    const seen: string[] = [];
    VersionFloor.subscribe((d) => seen.push(`${d.status}:${d.source}`));
    const first = VersionFloor.check();
    await new Promise((r) => setTimeout(r, 10));
    expect(pending).toHaveLength(1);
    await VersionFloor.reset();
    const second = VersionFloor.check();
    await new Promise((r) => setTimeout(r, 10));
    expect(pending).toHaveLength(2);
    pending[1]!(ok(200, 'soft_update.json'));
    expect((await second).status).toBe('softUpdate');
    pending[0]!(ok(200, 'force_update.json'));
    await first;
    expect(VersionFloor.getDecision().status).toBe('softUpdate');
    expect(seen).toEqual(['ok:fallback', 'softUpdate:network']);
    expect(storage.data.get(storageKeyFor(APP_KEY))).toContain('soft_update');
  });

  it('reset during a dismissal read: no stale emit and nothing saved', async () => {
    const base = new MemoryStorage();
    let gate: (() => void) | undefined;
    let gated = false;
    const storage: Storage = {
      read: async (key) => {
        if (gated) await new Promise<void>((resolve) => (gate = resolve));
        return base.read(key);
      },
      write: (key, value) => base.write(key, value),
      remove: (key) => base.remove(key),
    };
    const { transport } = setup({}, { storage });
    transport.script = [ok(200, 'soft_update.json')];
    await VersionFloor.check();
    const seen: string[] = [];
    VersionFloor.subscribe((d) => seen.push(`${d.status}:${d.source}`));
    gated = true;
    const dismissal = VersionFloor.dismissSoftUpdate();
    await new Promise((r) => setTimeout(r, 10));
    const resetting = VersionFloor.reset();
    gated = false;
    gate?.();
    await Promise.all([dismissal, resetting]);
    expect(seen).toEqual(['ok:fallback']);
    expect(VersionFloor.getDecision()).toMatchObject({ status: 'ok', source: 'fallback' });
    expect(base.data.size).toBe(0);
  });

  it('a stale failed check does not call onError after reset', async () => {
    const pending: ((r: TransportResult) => void)[] = [];
    const transport: Transport = {
      get: () => new Promise<TransportResult>((resolve) => pending.push(resolve)),
    };
    const { errors } = setup({}, { transport });
    const stale = VersionFloor.check();
    await new Promise((r) => setTimeout(r, 10));
    await VersionFloor.reset();
    pending[0]!({ type: 'response', status: 400, body: '' });
    await stale;
    expect(errors).toHaveLength(0);
  });

  it('dismissSoftUpdate stops the prompt and keeps the status', async () => {
    const { transport } = setup();
    transport.script = [ok(200, 'soft_update.json')];
    expect((await VersionFloor.check()).shouldPrompt).toBe(true);
    await VersionFloor.dismissSoftUpdate();
    expect(VersionFloor.getDecision()).toMatchObject({ status: 'softUpdate', shouldPrompt: false });
    expect(transport.requests).toHaveLength(1);
  });

  it('opens the store through the opener with an allowed scheme only', async () => {
    const open = jest.fn<Promise<boolean>, [string]>(() => Promise.resolve(true));
    const { transport } = setup({}, { urlOpener: { open } });
    transport.script = [ok(200, 'force_update.json')];
    await VersionFloor.check();
    expect(await VersionFloor.openStore()).toBe(true);
    expect(open).toHaveBeenCalledWith(VersionFloor.getDecision().update?.storeUrl);
    expect(open.mock.calls[0]![0]).toMatch(/^(https|itms-apps|market):/);
  });

  it('opens the maintenance link and returns false without one', async () => {
    const open = jest.fn<Promise<boolean>, [string]>(() => Promise.resolve(true));
    const { transport } = setup({}, { urlOpener: { open } });
    transport.script = [ok(200, 'maintenance_with_link.json')];
    await VersionFloor.check();
    expect(await VersionFloor.openMaintenanceLink()).toBe(true);
    transport.script = [ok(200, 'maintenance.json')];
    await VersionFloor.check({ force: true });
    expect(await VersionFloor.openMaintenanceLink()).toBe(false);
    expect(open).toHaveBeenCalledTimes(1);
  });

  it('returns false when no opener exists', async () => {
    const { transport } = setup();
    transport.script = [ok(200, 'force_update.json')];
    await VersionFloor.check();
    expect(await VersionFloor.openStore()).toBe(false);
  });
});

describe('never throws into host code', () => {
  const broken: Storage = {
    read: () => Promise.reject(new Error('read failed')),
    write: () => Promise.reject(new Error('write failed')),
    remove: () => Promise.reject(new Error('remove failed')),
  };

  it('survives a failing storage', async () => {
    const { transport } = setup({}, { storage: broken });
    transport.script = [ok(200, 'force_update.json')];
    const d = await VersionFloor.check();
    expect(d.status).toBe('forceUpdate');
    await expect(VersionFloor.reset()).resolves.toBeUndefined();
    await expect(VersionFloor.dismissSoftUpdate()).resolves.toBeUndefined();
  });

  it('survives a throwing transport and reports to onError', async () => {
    const { errors } = setup(
      {},
      {
        transport: {
          get: () => {
            throw new Error('boom');
          },
        },
      },
    );
    expect(await VersionFloor.check()).toMatchObject({ status: 'ok', source: 'fallback' });
    expect(errors.length).toBeGreaterThan(0);
  });

  it('survives a throwing onError, listener and environment', async () => {
    setup({
      onError: () => {
        throw new Error('host error');
      },
    });
    VersionFloor.subscribe(() => {
      throw new Error('listener');
    });
    await expect(VersionFloor.check()).resolves.toMatchObject({ source: 'fallback' });
    internals.resetForTesting();
    setup({}, {
      environment: () => {
        throw new Error('env');
      },
    });
    await expect(VersionFloor.check()).resolves.toMatchObject({ source: 'fallback' });
  });

  it('check before configure resolves ok', async () => {
    jest.spyOn(console, 'warn').mockImplementation(() => undefined);
    await expect(VersionFloor.check()).resolves.toMatchObject({ status: 'ok', source: 'fallback' });
  });
});

describe('stores options', () => {
  it('keeps holdUntilFirstDecision for the provider', () => {
    setup({ holdUntilFirstDecision: true });
    expect(internals.holdUntilFirstDecision()).toBe(true);
  });

  it('uses the default host for an empty or missing baseUrl and the given one otherwise', async () => {
    const hosts: string[] = [];
    for (const options of [{}, { baseUrl: '' }, { baseUrl: 'https://example.test/' }]) {
      const { transport } = setup(options);
      transport.script = [ok()];
      await VersionFloor.check();
      hosts.push(new URL(transport.requests[0]!.url).origin);
      internals.resetForTesting();
    }
    expect(hosts[0]).toBe(new URL(DEFAULT_BASE_URL).origin);
    expect(hosts[1]).toBe(hosts[0]);
    expect(hosts[2]).toBe('https://example.test');
  });
});

describe('public surface', () => {
  it('exposes only the methods of the shared API; provider wiring stays internal', () => {
    expect(Object.keys(VersionFloor).sort()).toEqual([
      'check',
      'configure',
      'dismissSoftUpdate',
      'getDecision',
      'openMaintenanceLink',
      'openStore',
      'reset',
      'subscribe',
    ]);
  });
});

describe('foreground trigger and first resolution', () => {
  type Listener = (state: string) => void;
  function fakeAppState() {
    const state = { listeners: [] as Listener[], removed: 0, currentState: 'active' };
    return {
      state,
      source: {
        currentState: 'active',
        addEventListener: (_t: 'change', l: Listener) => {
          state.listeners.push(l);
          return {
            remove: () => {
              state.removed += 1;
            },
          };
        },
      },
    };
  }

  it('checks once per transition to active and stops after a reset of the instance', async () => {
    const app = fakeAppState();
    const { transport } = setup({}, { appState: app.source });
    transport.script = [ok(), ok()];
    app.state.listeners[0]!('active');
    await new Promise((r) => setTimeout(r, 5));
    expect(transport.requests).toHaveLength(0);
    app.state.listeners[0]!('background');
    app.state.listeners[0]!('active');
    await new Promise((r) => setTimeout(r, 5));
    expect(transport.requests).toHaveLength(1);
    internals.resetForTesting();
    expect(app.state.removed).toBe(1);
  });

  it('reports firstResolved after the first check only', async () => {
    const { transport } = setup();
    expect(internals.firstResolved()).toBe(false);
    transport.script = [ok()];
    await VersionFloor.check();
    expect(internals.firstResolved()).toBe(true);
  });
});
