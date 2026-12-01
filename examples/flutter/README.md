# VersionFloor Flutter example

Shows the force update, soft update and maintenance screens of the `versionfloor` SDK
(`dependency path: ../../flutter`) against the local decision Worker.

## Run against the local Worker

1. From the repository root: `pnpm db:up`, `pnpm seed:dev` and `pnpm dev`. The seed prints an app
   key (`vf_pub_DevSeedProductionKey0001`) and the Worker listens on port 8788.
2. Start the example with the key and the Worker URL for your target:

| Target | `VF_BASE_URL` |
| --- | --- |
| Android emulator | `http://10.0.2.2:8788` |
| iOS simulator | `http://127.0.0.1:8788` |

```sh
flutter run \
  --dart-define=VF_BASE_URL=http://10.0.2.2:8788 \
  --dart-define=VF_APP_KEY=vf_pub_DevSeedProductionKey0001
```

The seeded rule force-updates every version below 2.0.0, so the example (version 1.0.0) shows the
force update screen. Add `--dart-define=VF_APP_VERSION=2.0.0` to override the version the SDK
sends and see the normal home page instead. If `VF_BASE_URL` or `VF_APP_KEY` is empty the app
shows a hint instead of starting the SDK.

Cleartext HTTP is for local development only: the Android debug manifest sets
`usesCleartextTraffic` (release builds do not), and the Debug configuration uses
`ios/Runner/Info-Debug.plist`, which sets `NSAllowsLocalNetworking` (local hosts only). Release and
Profile use `Info.plist` without it. Keep the two plists in step.

## Integration test

`integration_test/force_update_test.dart` starts a `dart:io` HTTP server on loopback that serves
the force update fixture, launches the app against it and checks the dialog and that a scrim tap and back do not
remove it. It needs no Worker.

```sh
flutter test integration_test -d <emulator or simulator id>
```
