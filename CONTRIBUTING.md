# Contributing

## Mirror model

This repository is a one-way mirror of the `sdks/` directory of a private
monorepo. Pull requests opened here are not merged directly: a maintainer
ports accepted changes into the monorepo by hand, and the next mirror run
brings them back. Issues live on this repository.

## Test commands

| SDK | Command |
| --- | --- |
| Flutter | `cd flutter && flutter pub get && dart format --output=none --set-exit-if-changed . && flutter analyze && flutter test && dart run tool/check_package.dart` |
| React Native | `pnpm --dir sdks install --frozen-lockfile`, then `pnpm --dir sdks --filter @versionfloor/react-native run lint`, `run typecheck`, `run test`, `run build`, `node react-native/scripts/check-size.mjs` |
| iOS | from `sdks/`: `swift build -Xswiftc -warnings-as-errors && swift test`, then `xcodebuild test -scheme VersionFloor -destination 'platform=iOS Simulator,name=<iPhone simulator>'` and `xcodebuild build -project examples/ios/VersionFloorExample.xcodeproj -scheme VersionFloorExample -destination 'platform=iOS Simulator,name=<iPhone simulator>'`, then `xcodebuild docbuild -scheme VersionFloor -destination 'generic/platform=iOS'`, `ios/scripts/undocumented-symbols.sh` and `examples/ios/scripts/ui-smoke.sh` |
| Android | `cd android && ./gradlew test lint apiCheck check`, then `cd examples/android && ./gradlew assembleDebug`; the instrumented smoke is `examples/android/scripts/smoke.sh` on an emulator you started |
| Stub server | `node --test tools/*.test.mjs` |

## CI

Shared logic lives in composite actions under `.github/actions/` (`test-flutter`, `test-react-native`, `test-ios`, `test-android`, `smoke-android`, `smoke-ios`, `detect-changes`), each with a `sdks-root` input: `.` in this mirror, `sdks` in the monorepo. Workflows: `ci.yml` (unit and scenario jobs, one per SDK, on pull requests and pushes to `main`), `smoke.yml` (emulator and simulator smoke, nightly and on `release/**`), `codeql.yml`. A change under one SDK directory runs only that SDK's job; a change under `contract/`, `.github/` or `tools/` runs all four, and `Package.swift` runs iOS. Every `uses:` is a commit SHA or a local path (`node tools/check-action-pins.mjs .github`), and no job uses a secret.

Before opening a pull request run the commands of the table above; CI runs the same commands, so a green local run is the expected state. The Flutter job pins Flutter 3.41.6, the version the SDK was verified with; the package floor is 3.38.1.

## Parity rule

A capability ships in the same minor version for all four SDKs. An SDK release
is at parity when every row of [PARITY.md](PARITY.md) is `done` or `n/a` with a
reason and it passes every shared scenario and fixture of the contract version
it targets. Patch versions are independent.
