# VersionFloor Expo example

Shows the force update, soft update and maintenance screens of `@versionfloor/react-native` in an
Expo app (SDK 54, React Native 0.81). The SDK comes from the workspace (`workspace:*`) and the app
detects its version and build with `expo-application`; storage is AsyncStorage.

## Configuration

Expo inlines `EXPO_PUBLIC_*` variables when Metro bundles, so set them before `expo start` and
restart Metro after a change.

| Variable | Meaning |
| --- | --- |
| `EXPO_PUBLIC_VF_BASE_URL` | Decision host. Empty uses the SDK default. |
| `EXPO_PUBLIC_VF_APP_KEY` | Public app key. Required: without it the app shows a hint. |
| `EXPO_PUBLIC_VF_APP_VERSION` | Optional `appVersion` override. |
| `EXPO_PUBLIC_VF_BUILD_NUMBER` | Optional `buildNumber` override. Set it with the version in Expo Go, whose own build would otherwise be sent. |

Host addresses for a decision server on your computer:

| Target | `EXPO_PUBLIC_VF_BASE_URL` |
| --- | --- |
| Android emulator | `http://10.0.2.2:<port>` |
| iOS simulator | `http://127.0.0.1:<port>` |

The local decision Worker listens on port 8788 (`pnpm db:up`, `pnpm seed:dev`, `pnpm dev` from the
repository root; seeded key `vf_pub_DevSeedProductionKey0001`). Without a Worker, use the stub
server, which answers every app key with a fixture from `sdks/contract/fixtures/responses`:

```sh
node sdks/tools/stub-server.mjs --port 8790 --fixture force_update
curl 'http://127.0.0.1:8790/__set?fixture=maintenance_with_link'   # switch the fixture
```

## Run

```sh
pnpm --dir sdks install
cd sdks/examples/expo
EXPO_PUBLIC_VF_BASE_URL=http://127.0.0.1:8790 \
EXPO_PUBLIC_VF_APP_KEY=vf_pub_abcdefghijklmnopqrstuvwx \
pnpm exec expo start
```

Press `i` or `a` to open Expo Go on a booted simulator or emulator. Tap "Check now" after you
switch the stub fixture; the force update screen stays up until a check returns another status.

## Expo Go caveat

Expo Go reports its own version and build, not the app's, so the version the SDK sends is Expo
Go's. Pass `EXPO_PUBLIC_VF_APP_VERSION` and `EXPO_PUBLIC_VF_BUILD_NUMBER` (the SDK `appVersion` and `buildNumber` options), or use a development build
(`expo run:ios`, `expo run:android` or EAS) where `expo-application` returns the app's own values.

Cleartext HTTP to the local server works in Expo Go. A development build needs cleartext allowed
for your host (Android `usesCleartextTraffic` through `expo-build-properties`, iOS
`NSAllowsLocalNetworking`); release builds must use HTTPS.

## Metro and pnpm

`metro.config.js` makes bare imports from the SDK sources resolve from this app, so `react`,
`react-native` and the Expo modules exist once in the bundle even though the SDK workspace has its
own copies. pnpm's default linker works; `node-linker=hoisted` is not needed.

`pnpm exec tsc --noEmit` type-checks the app.

## Device run (TASK-063, 2026-12-02)

Expo Go 54 on an Android API 35 emulator (`google_apis_playstore`, arm64) and an iOS 26.0 simulator
(iPhone 17), against `stub-server.mjs` behind a logging proxy. The apps were opened with
`exp://<host>:<port>?disableOnboarding=1` (Expo Go still showed its developer-menu intro on iOS;
it was dismissed by hand).

| Platform | Request seen by the server | Screens confirmed |
| --- | --- | --- |
| Android | `platform=android&version=54.0.8&build=416&locale=en-US&os_version=15` (Expo Go's own version and build, read by `expo-application`; no override set) | force update, maintenance with end time and link, soft update |
| iOS | `platform=ios&version=1.0.0&build=54.0.7&locale=en-TR&os_version=26.0` (`version` from `EXPO_PUBLIC_VF_APP_VERSION`, `build` from `expo-application`) | force update, maintenance with end time and link, soft update |

All requests carried `X-VersionFloor-SDK: react-native/0.1.0`. On Android the back button left the
force update and maintenance screens up, and a system font scale of 2.0 kept them readable (title
and buttons wrap, content scrolls). Not tried: a development build (Expo Go only), RTL,
VoiceOver, TalkBack, dark mode.

## Smoke test

`scripts/smoke.sh <android|ios>` starts the stub server (`--ttl 2`), Metro and the Maestro flow `.maestro/force-update.yaml` against the development build. The flow checks that a tap on the scrim leaves the force update and maintenance dialogs up (and back on Android). Start your own emulator or simulator first and pass it: `ANDROID_SERIAL=emulator-5554 scripts/smoke.sh android` or `SIM_UDID=<udid> scripts/smoke.sh ios`. Needs the Maestro CLI. Stub and Metro stop when the script exits.
