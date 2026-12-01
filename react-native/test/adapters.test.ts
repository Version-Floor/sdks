/* eslint-disable @typescript-eslint/no-require-imports */
import type { Environment } from '../src/core/interfaces';
import { Reporter } from '../src/core/interfaces';

interface Platform {
  OS: string;
  Version?: unknown;
  constants?: Record<string, unknown>;
}

const IOS: Platform = { OS: 'ios', Version: '17.4', constants: {} };
const ANDROID: Platform = { OS: 'android', Version: 34, constants: { Release: '14' } };

interface Loaded {
  resolveEnvironment: (o: object) => Environment;
  readOsVersion: () => string | undefined;
  resolveStorage: (r: Reporter) => { constructor: { name: string } };
}

const mockState: { platform: Platform; mods: Record<string, unknown> } = {
  platform: IOS,
  mods: {},
};

jest.mock('react-native', () => ({
  Platform: new Proxy({}, { get: (_t, prop) => (mockState.platform as unknown as Record<string, unknown>)[prop as string] }),
}));

function mockModule(name: string): unknown {
  if (!(name in mockState.mods)) throw new Error(`Cannot find module '${name}'`);
  return mockState.mods[name];
}

jest.mock('expo-application', () => mockModule('expo-application'), { virtual: true });
jest.mock('expo-localization', () => mockModule('expo-localization'), { virtual: true });
jest.mock('react-native-device-info', () => mockModule('react-native-device-info'), {
  virtual: true,
});
jest.mock(
  '@react-native-async-storage/async-storage',
  () => mockModule('@react-native-async-storage/async-storage'),
  { virtual: true },
);

function load(platform: Platform, mocks: Record<string, unknown> = {}): Loaded {
  mockState.platform = platform;
  mockState.mods = mocks;
  jest.resetModules();
  return {
    ...(require('../src/adapters/resolve') as object),
    ...(require('../src/adapters/storage') as object),
  } as Loaded;
}

const EXPO_APP = { nativeApplicationVersion: '1.2.3', nativeBuildVersion: '45' };
const EXPO_LOC = { getLocales: () => [{ languageTag: 'tr-TR' }] };
const DEVICE_INFO = { default: { getVersion: () => '4.5.6', getBuildNumber: () => '78' } };
const ASYNC_STORAGE = {
  default: { getItem: jest.fn(), setItem: jest.fn(), removeItem: jest.fn() },
};

afterEach(() => {
  jest.resetModules();
});

describe('adapter resolution order', () => {
  it('loads with none of the optional peers: memory storage, one warning, Intl locale', () => {
    const m = load(IOS);
    const env = m.resolveEnvironment({});
    expect(env.platform).toBe('ios');
    expect(env.appVersion).toBeUndefined();
    expect(env.buildNumber).toBeUndefined();
    expect(env.locale).toEqual(expect.any(String));
    const sink = jest.fn();
    const storage = m.resolveStorage(new Reporter('warning', undefined, sink));
    expect(storage.constructor.name).toBe('MemoryStorage');
    expect(sink).toHaveBeenCalledTimes(1);
  });

  it('prefers explicit options over Expo over device info', () => {
    const mocks = {
      'expo-application': EXPO_APP,
      'expo-localization': EXPO_LOC,
      'react-native-device-info': DEVICE_INFO,
    };
    const m = load(IOS, mocks);
    expect(m.resolveEnvironment({ appVersion: '9.9', locale: 'de' })).toMatchObject({
      appVersion: '9.9',
      buildNumber: '45',
      locale: 'de',
    });
    expect(m.resolveEnvironment({})).toMatchObject({
      appVersion: '1.2.3',
      buildNumber: '45',
      locale: 'tr-TR',
    });
  });

  it.each([
    ['expo-application only', { 'expo-application': EXPO_APP }, { appVersion: '1.2.3', buildNumber: '45' }],
    ['expo-localization only', { 'expo-localization': EXPO_LOC }, { locale: 'tr-TR' }],
    ['device info only', { 'react-native-device-info': DEVICE_INFO }, { appVersion: '4.5.6', buildNumber: '78' }],
  ])('loads with %s', (_name, mocks, expected) => {
    expect(load(IOS, mocks).resolveEnvironment({})).toMatchObject(expected);
  });

  it('falls back to device info when Expo has no value', () => {
    const m = load(IOS, {
      'expo-application': { nativeApplicationVersion: null, nativeBuildVersion: null },
      'react-native-device-info': DEVICE_INFO,
    });
    expect(m.resolveEnvironment({})).toMatchObject({ appVersion: '4.5.6', buildNumber: '78' });
  });

  it('ignores a module that throws', () => {
    const m = load(IOS, {
      'react-native-device-info': {
        default: {
          getVersion: () => {
            throw new Error('native module missing');
          },
        },
      },
    });
    expect(m.resolveEnvironment({}).appVersion).toBeUndefined();
  });

  it('uses AsyncStorage when present, as default or named export', () => {
    const sink = jest.fn();
    const named = { AsyncStorage: ASYNC_STORAGE.default };
    for (const mod of [ASYNC_STORAGE, named, ASYNC_STORAGE.default]) {
      const m = load(IOS, { '@react-native-async-storage/async-storage': mod });
      expect(m.resolveStorage(new Reporter('warning', undefined, sink)).constructor.name).toBe(
        'AsyncStorageAdapter',
      );
    }
    expect(sink).not.toHaveBeenCalled();
  });
});

describe('os_version source', () => {
  it('uses Platform.Version on iOS', () => {
    expect(load(IOS).readOsVersion()).toBe('17.4');
  });

  it('uses Platform.constants.Release on Android, not the API level', () => {
    expect(load(ANDROID).readOsVersion()).toBe('14');
  });

  it.each([
    ['iOS Version missing', { OS: 'ios' }],
    ['iOS Version not a string', { OS: 'ios', Version: 17 }],
    ['Android Release missing', { OS: 'android', Version: 34, constants: {} }],
    ['Android Release not a string', { OS: 'android', constants: { Release: 14 } }],
    ['other platform', { OS: 'web', Version: '1' }],
  ])('is undefined when %s', (_name, platform) => {
    expect(load(platform).readOsVersion()).toBeUndefined();
  });

  it('reports the platform in the environment', () => {
    expect(load(ANDROID).resolveEnvironment({})).toMatchObject({ platform: 'android', osVersion: '14' });
  });
});
