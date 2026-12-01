import type { Options } from '../core/models';
import { loadDeviceInfo, loadExpoApplication, loadExpoLocalization } from './optional';

/** Fields one source can supply. Every field is optional: first match wins per field. */
export interface AppInfo {
  appVersion?: string | undefined;
  buildNumber?: string | undefined;
  locale?: string | undefined;
}

type Obj = Record<string, unknown>;

function nonEmpty(v: unknown): string | undefined {
  return typeof v === 'string' && v.trim() !== '' ? v : undefined;
}

function ns(mod: unknown): Obj | undefined {
  if (typeof mod !== 'object' && typeof mod !== 'function') return undefined;
  return mod === null ? undefined : (mod as Obj);
}

function safe<T>(read: () => T | undefined): T | undefined {
  try {
    return read();
  } catch {
    return undefined;
  }
}

export function optionsInfo(options: Options): AppInfo {
  return {
    appVersion: nonEmpty(options.appVersion),
    buildNumber: nonEmpty(options.buildNumber),
    locale: nonEmpty(options.locale),
  };
}

export function expoInfo(): AppInfo {
  const app = ns(loadExpoApplication());
  const loc = ns(loadExpoLocalization());
  return {
    appVersion: safe(() => nonEmpty(app?.['nativeApplicationVersion'])),
    buildNumber: safe(() => nonEmpty(app?.['nativeBuildVersion'])),
    locale: safe(() => {
      const getLocales = loc?.['getLocales'];
      if (typeof getLocales !== 'function') return undefined;
      const first = (getLocales as () => unknown)();
      const tag = Array.isArray(first) ? ns(first[0] as unknown)?.['languageTag'] : undefined;
      return nonEmpty(tag);
    }),
  };
}

export function deviceInfo(): AppInfo {
  const mod = ns(loadDeviceInfo());
  const api = ns(mod?.['default']) ?? mod;
  const call = (name: string): string | undefined =>
    safe(() => {
      const fn = api?.[name];
      return typeof fn === 'function' ? nonEmpty((fn as () => unknown).call(api)) : undefined;
    });
  return { appVersion: call('getVersion'), buildNumber: call('getBuildNumber') };
}

export function intlLocale(): string | undefined {
  return safe(() => nonEmpty(new Intl.DateTimeFormat().resolvedOptions().locale));
}

/** Merges sources in order; the first non-empty value of each field wins. */
export function mergeInfo(sources: AppInfo[]): AppInfo {
  const out: AppInfo = {};
  for (const key of ['appVersion', 'buildNumber', 'locale'] as const) {
    for (const source of sources) {
      const value = source[key];
      if (value !== undefined) {
        out[key] = value;
        break;
      }
    }
  }
  return out;
}
