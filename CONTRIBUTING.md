# Contributing

## Mirror model

This repository is a one-way mirror of the `sdks/` directory of a private
monorepo. Pull requests opened here are not merged directly: a maintainer
ports accepted changes into the monorepo by hand, and the next mirror run
brings them back. Issues live on this repository.

## Test commands

| SDK | Command |
| --- | --- |
| Flutter | filled by TASK-059 |
| React Native | `pnpm --dir sdks install --frozen-lockfile`, then `pnpm --dir sdks --filter @versionfloor/react-native run lint`, `run typecheck`, `run test`, `run build`, `node react-native/scripts/check-size.mjs` |
| iOS | from `sdks/`: `swift build -Xswiftc -warnings-as-errors && swift test`, then `xcodebuild test -scheme VersionFloor -destination 'platform=iOS Simulator,name=<iPhone simulator>'` and `xcodebuild build -project examples/ios/VersionFloorExample.xcodeproj -scheme VersionFloorExample -destination 'platform=iOS Simulator,name=<iPhone simulator>'`, then `xcodebuild docbuild -scheme VersionFloor -destination 'generic/platform=iOS'`, `ios/scripts/undocumented-symbols.sh` and `examples/ios/scripts/ui-smoke.sh` |
| Android | `cd android && ./gradlew test lint apiCheck check`, then `cd examples/android && ./gradlew assembleDebug`; the instrumented smoke is `examples/android/scripts/smoke.sh` on an emulator you started |
| Stub server | `node --test tools/` |

## Parity rule

A capability ships in the same minor version for all four SDKs. An SDK release
is at parity when every row of [PARITY.md](PARITY.md) is `done` or `n/a` with a
reason and it passes every shared scenario and fixture of the contract version
it targets. Patch versions are independent.
