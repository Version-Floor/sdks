import { Platform } from 'react-native';
import type { Environment } from '../core/interfaces';
import type { Options } from '../core/models';
import { deviceInfo, expoInfo, intlLocale, mergeInfo, optionsInfo } from './appInfo';

/** Platform OS version from React Native core (06 section 4), as a raw string. */
export function readOsVersion(): string | undefined {
  try {
    if (Platform.OS === 'ios') {
      const v: unknown = Platform.Version;
      return typeof v === 'string' ? v : undefined;
    }
    if (Platform.OS === 'android') {
      const release: unknown = Platform.constants.Release;
      return typeof release === 'string' ? release : undefined;
    }
  } catch {
    // Detection failure means the parameter is omitted.
  }
  return undefined;
}

/** Explicit options, then Expo modules, then react-native-device-info, then `Intl`. */
export function resolveEnvironment(options: Options): Environment {
  const info = mergeInfo([optionsInfo(options), expoInfo(), deviceInfo(), { locale: intlLocale() }]);
  const env: Environment = { platform: Platform.OS };
  const osVersion = readOsVersion();
  if (osVersion !== undefined) env.osVersion = osVersion;
  if (info.appVersion !== undefined) env.appVersion = info.appVersion;
  if (info.buildNumber !== undefined) env.buildNumber = info.buildNumber;
  if (info.locale !== undefined) env.locale = info.locale;
  return env;
}
