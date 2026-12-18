<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/Version-Floor/sdks/main/assets/header-dark.svg">
  <img alt="VersionFloor" src="https://raw.githubusercontent.com/Version-Floor/sdks/main/assets/header-light.svg" width="360">
</picture>

# VersionFloor for React Native and Expo

## What it does

Force update, soft update and maintenance mode for Flutter, React Native, iOS and Android.

TypeScript only, no native code: it runs in bare apps, Expo development builds and Expo Go. The VersionFloor service decides; this package asks it, caches the answer and shows the screen. It never parses or compares versions on the device.

## Requirements

- React Native 0.77 or later, Expo SDK 54 or later and React 18.2 or later.
- Added size under 30 KB minified (`scripts/check-size.mjs`).
- Optional helpers, installed as needed: `expo-application` and `expo-localization` (or `react-native-device-info`) to read the app version and locale, and `@react-native-async-storage/async-storage` to keep the cache across restarts. See "Adapters" below.

## Install

For a bare React Native app (no Expo), install the SDK with two helpers: `react-native-device-info` (the app version; without a version source no check is sent unless you pass `appVersion` yourself) and AsyncStorage (keeps the cache across restarts). Then link the iOS pods:

```sh command
npm install @versionfloor/react-native react-native-device-info @react-native-async-storage/async-storage
cd ios && pod install
```

In an Expo app, install the SDK first:

```sh command
npm install @versionfloor/react-native
```

Then add the helpers with the Expo installer so the versions match your SDK:

```sh command
npx expo install expo-application expo-localization @react-native-async-storage/async-storage
```

## Configure with your app keys

Wrap your app in `VersionFloorProvider`. The testing key is used in development (`__DEV__`) and the production key in release builds. The app keys are public identifiers, not secrets. Your app has one key for Testing and one for Production, both on the Install tab. Store builds use Production.

```tsx source="sdks/examples/expo/quickstart/Quickstart.tsx#configure"
import { VersionFloorProvider } from '@versionfloor/react-native';

export default function App() {
  return (
    <VersionFloorProvider
      appKey={__DEV__ ? '<YOUR_TESTING_APP_KEY>' : '<YOUR_PRODUCTION_APP_KEY>'}
    >
      <RootNavigator />
    </VersionFloorProvider>
  );
}
```

Expo Go reports its own version and build, not your app's. In Expo Go pass both `appVersion` and `buildNumber` in `options`, or test with a development build; the quickstart shows the code.

## Add the gate UI

The provider is the gate. It draws the force update, soft update and maintenance screens above your content, as a centered card over a dim scrim with your app visible behind. The blocking ones have no close control and ignore the Android back button and taps on the scrim. It accepts `theme` and per-state render props (`VfTheme`, `VfRenderScreen`). A render prop replaces the whole presentation: your output is drawn alone in a transparent full-screen modal, with no card or scrim, so you handle insets and layout yourself.

## Verify the first check

Run a debug build with the testing key. The Install tab of your app changes from "Waiting for the first check" to "First check received" within a few seconds. To see a screen, publish a force update rule that matches your version to Testing.

## Custom UI with the headless API

The `useVersionFloor` hook returns the current `decision` and the `check` and `reset` functions:

```tsx source="sdks/examples/expo/quickstart/Headless.tsx#headless"
import { Button, Text } from 'react-native';
import { useVersionFloor } from '@versionfloor/react-native';

export function StatusLine() {
  const { decision, check } = useVersionFloor();
  return (
    <>
      <Text>{decision.status}</Text>
      <Button title="Check now" onPress={() => void check({ force: true })} />
    </>
  );
}
```

## Links

- [Quickstart](https://versionfloor.com/docs/quickstart/react-native/)
- [Playground](https://versionfloor.com/playground/): try a decision without an app.
- [Licence](https://github.com/Version-Floor/sdks/blob/main/LICENSE): MIT.
- [Changelog](https://github.com/Version-Floor/sdks/blob/main/react-native/CHANGELOG.md)
- [Privacy](https://github.com/Version-Floor/sdks/blob/main/PRIVACY.md): what a check sends and stores.

## Set up with a coding agent

Paste this prompt into your own coding agent. It installs the SDK and tells you what it changed, and it never needs a secret key.
Replace both key placeholders with the keys shown on the Install tab of your app, or copy the prompt from the Install tab with your keys already filled in.

```text
Add VersionFloor force update to this React Native app.

Facts about VersionFloor (do not change them):
- The server decides everything. The app never compares versions and never contains update rules. Do not write any version comparison, parsing or "is outdated" logic. The SDK reads the app version and build itself: do not pass or hardcode a version unless a step below says so. Let the SDK show its own screens.
- App keys are public identifiers and are safe in the app. Use the two keys below. Never ask me for, write down or search for a key that starts with vf_sec_; the SDK does not need it.
- The testing key is for debug builds and the production key for store builds, chosen by build mode in the snippet below.

This app in VersionFloor: iOS bundle ID not set, App Store ID not set, Android package not set. If this project's identifiers differ, stop and ask me before changing anything.

Steps:
1. Read the quickstart for React Native: https://versionfloor.com/docs/quickstart/react-native/ . If you cannot fetch it, use the snippet here and the README inside the installed package.
2. Install:
npm install @versionfloor/react-native react-native-device-info @react-native-async-storage/async-storage
cd ios && pod install
3. Initialize exactly as below. Keep both keys; do not merge them into one.
import { VersionFloorProvider } from '@versionfloor/react-native';

export default function App() {
  return (
    <VersionFloorProvider
      appKey={__DEV__ ? '<YOUR_TESTING_APP_KEY>' : '<YOUR_PRODUCTION_APP_KEY>'}
    >
      <RootNavigator />
    </VersionFloorProvider>
  );
}
4. Do not call the VersionFloor decision API yourself with these keys, for example with curl. It would register a first check although no app ran.
5. Verify: run the project's type-check or build and fix errors you caused. Then run the app in a debug build on a simulator or emulator, so the SDK makes its own first check.
6. Tell me the files you changed, anything you were unsure about, and that the first check shows under Install in the VersionFloor dashboard, as "Testing" (debug builds).
Leave the changes uncommitted. Work on a new branch only if I ask.
```

For an Expo app, copy the Expo prompt from the Install tab instead. It adds the helper install and the Expo Go note.

## Imperative API

Outside React, configure the SDK and read decisions directly:

```ts
import { VersionFloor } from '@versionfloor/react-native';

VersionFloor.configure(__DEV__ ? '<YOUR_TESTING_APP_KEY>' : '<YOUR_PRODUCTION_APP_KEY>');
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

First match wins per field: explicit options, then `expo-application` (version, build) and `expo-localization` (locale), then `react-native-device-info`. Storage uses AsyncStorage when installed, otherwise memory only with one developer warning. Without a version source, pass `appVersion` in `options`.

Expo Go reports its own version and build, not your app's. Pass `appVersion` and `buildNumber` (fields merge one by one, so a missing `buildNumber` would come from Expo Go), or use a development build.

The adapters rely on optional `require` calls. Keep `transformer.allowOptionalDependencies` on in a custom `metro.config.js` (the React Native and Expo default), or install all four peers. With it off, the bundle fails when a peer is missing.

## Failure behavior

The SDK fails open. A network error, timeout or 5xx is retried once after 500 ms; a 4xx or 429 is not retried. If the check still fails, a cached blocking decision (force update or maintenance) is kept while it is inside its TTL plus stale window (`staleCache`); anything else becomes `ok` with source `fallback`. The SDK never throws into your app; errors go to `onError`.

## Privacy

A check sends platform, version, build, locale and `os_version`, plus the header `X-VersionFloor-SDK`. It stores the last decision and soft update dismissals in AsyncStorage. See [PRIVACY.md](https://github.com/Version-Floor/sdks/blob/main/PRIVACY.md).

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
