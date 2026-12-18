<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/header-dark.svg">
  <img alt="VersionFloor" src="assets/header-light.svg" width="360">
</picture>

# VersionFloor SDKs

Force update, soft update and maintenance mode for Flutter, React Native, iOS and Android.

The product name is VersionFloor. The SDKs are published as 0.1.x pre-releases (Flutter and Android 0.1.1, iOS and React Native 0.1.0).

| SDK | Package | Registry | Platform floors | Directory | Status |
| --- | --- | --- | --- | --- | --- |
| Flutter | `versionfloor` | pub.dev | Flutter 3.38, Dart 3.10, iOS and Android | `flutter/` | 0.1.1 |
| React Native and Expo | `@versionfloor/react-native` | npm | React Native 0.77, Expo SDK 54 | `react-native/` | 0.1.0 |
| Native iOS | `VersionFloor` | Swift Package Manager (git tags) | iOS 15 | `ios/`, `Package.swift` | 0.1.0 (tag `0.1.0`) |
| Native Android | `com.versionfloor:versionfloor`, `com.versionfloor:versionfloor-compose` | Maven Central | minSdk 23 | `android/` | 0.1.1 |

## Install and configure

Every SDK takes both public app keys of your app, one for Testing and one for Production, and picks one by build mode. The keys are public identifiers, not secrets, and store builds use Production. The keys are on the Install tab of your app in the dashboard, which also offers a prompt for your coding agent.

| SDK | Install | Build mode switch |
| --- | --- | --- |
| Flutter | `flutter pub add versionfloor` | `kDebugMode` |
| React Native and Expo | `npm install @versionfloor/react-native` | `__DEV__` |
| Native iOS | `.package(url: "https://github.com/Version-Floor/sdks.git", from: "0.1.0")` | `#if DEBUG` |
| Native Android | `implementation("com.versionfloor:versionfloor:0.1.1")` | `BuildConfig.DEBUG` |

Each SDK directory has a README with the full steps. Docs: [quickstarts](https://versionfloor.com/docs/quickstart/flutter/) and the [playground](https://versionfloor.com/playground/). Licence: [MIT](LICENSE).

## Contract kit

`contract/` holds the OpenAPI document, response fixtures and state machine scenarios. Every SDK parses the fixtures and runs every scenario through injected clock, transport and storage. Do not edit it by hand in an SDK change.

## Tests

| SDK | Command |
| --- | --- |
| Flutter | `cd flutter && flutter pub get && dart format --output=none --set-exit-if-changed . && flutter analyze && flutter test` |
| React Native | `pnpm --dir sdks install --frozen-lockfile`, then `pnpm --dir sdks --filter @versionfloor/react-native run lint`, `run typecheck`, `run test`, `run build`, `node react-native/scripts/check-size.mjs` |
| iOS | `swift build --package-path . -Xswiftc -warnings-as-errors && swift test --package-path . && xcodebuild test -scheme VersionFloor -destination 'platform=iOS Simulator,name=<iPhone simulator>' && examples/ios/scripts/ui-smoke.sh` (macOS with Xcode, run from `sdks/`; the example app has its own project in `examples/ios`; the smoke script creates and deletes its own simulator) |
| Android | `cd android && ./gradlew test lint apiCheck check`, then `cd examples/android && ./gradlew assembleDebug`; the instrumented smoke is `examples/android/scripts/smoke.sh` on an emulator you started |
| Stub server | `node --test tools/*.test.mjs` |

`tools/stub-server.mjs` serves a fixture for smoke tests: `node tools/stub-server.mjs --port 8787 --fixture ok [--print-headers]`. `GET /__set?fixture=<name>` or `?http=<status>` switches the answer, `?ttl=<seconds>` (or `--ttl`) overrides `cache.ttl_seconds` and `?ttl=` clears it, `GET /__requests` returns the decision request count. `--print-headers` also prints the query string of each decision request.

## CI

Shared logic lives in composite actions under `.github/actions/` (`test-flutter`, `test-react-native`, `test-ios`, `test-android`, `smoke-android`, `smoke-ios`, `detect-changes`), each with a `sdks-root` input: `.` in this mirror, `sdks` in the monorepo. Workflows: `ci.yml` (unit and scenario jobs, one per SDK, on pull requests and pushes to `main`), `smoke.yml` (emulator and simulator smoke, nightly and on `release/**`), `codeql.yml`. A change under one SDK directory runs only that SDK's job; a change under `contract/`, `.github/` or `tools/` runs all four, and `Package.swift` runs iOS. Every `uses:` is a commit SHA or a local path (`node tools/check-action-pins.mjs .github`), and no job uses a secret.

## Parity and privacy

[PARITY.md](PARITY.md) defines "done" for every SDK. [PRIVACY.md](PRIVACY.md) states what a check sends and stores. The hosted service is governed by the Terms (https://versionfloor.com/legal/terms).

## Mirror model

This repository is a one-way mirror of the `sdks/` directory of a private monorepo. External pull requests are ported by hand, and issues live on the public repository. See [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).
