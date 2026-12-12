<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/header-dark.svg">
  <img alt="VersionFloor" src="../assets/header-light.svg" width="360">
</picture>

# VersionFloor for React Native and Expo

Force update, soft update and maintenance mode for React Native apps. TypeScript only, no native code: it runs in bare apps, Expo development builds and Expo Go. The package name `@versionfloor/react-native` is a placeholder until the npm scope is registered, and nothing is published yet.

Floors: React Native 0.77, React 18.2. Added size under 30 KB minified (`scripts/check-size.mjs`).

## Install

```sh
npm install @versionfloor/react-native
```

Optional peers, install the ones your app needs (see "Adapters"): `@react-native-async-storage/async-storage`, `expo-application`, `expo-localization`, `react-native-device-info`.

## Provider and hook

```tsx
import { VersionFloorProvider, useVersionFloor } from '@versionfloor/react-native';

export default function Root() {
  return (
    <VersionFloorProvider appKey="vf_pub_...">
      <App />
    </VersionFloorProvider>
  );
}

function Debug() {
  const { decision, check, reset } = useVersionFloor();
  return <Button title={decision.status} onPress={() => void check({ force: true })} />;
}
```

The provider configures the SDK, draws the blocking and soft update screens above your content and accepts `theme` and per-state render props (`VfTheme`, `VfRenderScreen`). A render prop replaces the whole presentation: your output is drawn alone in a transparent full-screen modal, with no card or scrim around it, so you handle insets and layout yourself. Back is still ignored on the blocking screens and dismisses the soft update. All three default screens are a centered card over a dim scrim, with your app visible behind. The blocking ones (force update, maintenance) have no close control and ignore the Android back button and taps on the scrim.

## Imperative API

```ts
import { VersionFloor } from '@versionfloor/react-native';

VersionFloor.configure('vf_pub_...', { appVersion: '1.4.0' });
const decision = await VersionFloor.check();
const stop = VersionFloor.subscribe((d) => console.log(d.status));
```

## Options

| Option | Meaning |
| --- | --- |
| `baseUrl` | Decision host. Missing or an empty string uses the default |
| `appVersion`, `buildNumber`, `locale` | Override what the adapters detect |
| `requestTimeout` | Milliseconds, default 5000 |
| `autoCheck` | Check on configure, default true. The foreground check always runs |
| `enabled` | Default true. False makes every check return `ok` |
| `holdUntilFirstDecision` | Provider shows an empty view for up to 2 seconds while the first check runs, default false |
| `logLevel` | Default `warning` |
| `onError` | Called with a `VersionFloorError` |

`os_version` comes from React Native core and has no option.

## Adapters

First match wins per field: explicit options, then `expo-application` (version, build) and `expo-localization` (locale), then `react-native-device-info`. Storage uses AsyncStorage when installed, otherwise memory only with one developer warning. Without a version source, pass `appVersion`.

Expo Go reports its own version and build, not your app's. Pass `appVersion` and `buildNumber` (fields merge one by one, so a missing `buildNumber` would come from Expo Go), or use a development build.

The adapters rely on optional `require` calls. Keep `transformer.allowOptionalDependencies` on in a custom `metro.config.js` (the React Native and Expo default), or install all four peers. With it off, the bundle fails when a peer is missing.

## Failure behavior

The SDK fails open. A network error, timeout or 5xx is retried once after 500 ms; a 4xx or 429 is not retried. If the check still fails, a cached blocking decision (force update or maintenance) is kept while it is inside its TTL plus stale window (`staleCache`); anything else becomes `ok` with source `fallback`. The SDK never throws into your app; errors go to `onError`.

## Privacy

A check sends platform, version, build, locale and `os_version`, plus the header `X-VersionFloor-SDK`. It stores the last decision and soft update dismissals in AsyncStorage. See [PRIVACY.md](../PRIVACY.md).

## Development

```sh
pnpm --dir sdks install --frozen-lockfile
pnpm --dir sdks --filter @versionfloor/react-native run lint
pnpm --dir sdks --filter @versionfloor/react-native run typecheck
pnpm --dir sdks --filter @versionfloor/react-native run test
pnpm --dir sdks --filter @versionfloor/react-native run build
node sdks/react-native/scripts/check-size.mjs
```

Builds are ESM, CommonJS and type declarations (`react-native-builder-bob`). Examples: `examples/expo` (Expo, with the Maestro smoke flow) and `examples/react-native` (bare app).
