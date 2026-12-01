# VersionFloor for React Native and Expo

TypeScript only, no native code: it runs in bare apps, Expo development builds and Expo Go. The package name `@versionfloor/react-native` is a placeholder until the npm scope is registered. This is the core (TASK-062); the provider, hook and ready-made screens arrive with TASK-063.

```ts
import { VersionFloor } from '@versionfloor/react-native';

VersionFloor.configure('vf_pub_...', { appVersion: '1.4.0' });
const decision = await VersionFloor.check();
const stop = VersionFloor.subscribe((d) => console.log(d.status));
```

## Optional peers

Resolved at runtime, first match wins per field: explicit options, then `expo-application` and `expo-localization`, then `react-native-device-info`. Storage uses `@react-native-async-storage/async-storage` when installed, otherwise memory only with one developer warning. Without a version source, pass `appVersion` (Expo Go reports its own version, so pass it there).

## Options

`baseUrl`, `appVersion`, `buildNumber`, `locale`, `requestTimeout` (milliseconds, default 5000), `autoCheck`, `enabled`, `holdUntilFirstDecision`, `logLevel`, `onError`. `os_version` comes from React Native core and has no option.

## Development

```sh
pnpm --dir sdks install --frozen-lockfile
pnpm --dir sdks --filter @versionfloor/react-native run lint
pnpm --dir sdks --filter @versionfloor/react-native run typecheck
pnpm --dir sdks --filter @versionfloor/react-native run test
pnpm --dir sdks --filter @versionfloor/react-native run build
```
