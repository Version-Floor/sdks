# Android example

A small app with two activities: `ViewActivity` (a plain `Activity`, screens drawn by `VersionFloorPresenter`) and `ComposeActivity` (screens drawn by `VersionFloor { }` from `versionfloor-compose`). The build includes `../../android` as a composite build, so it always uses the SDK sources of this repository.

## Build

```sh
./gradlew assembleDebug
```

Pass the decision host and the app key as Gradle properties (both have defaults that match the local stub server):

```sh
./gradlew assembleDebug -PvgBaseUrl=http://10.0.2.2:8787 -PvgAppKey=vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2
```

Cleartext HTTP is allowed in the debug build only (`app/src/debug/AndroidManifest.xml`).

## Run against a local server

An emulator reaches the host machine at `10.0.2.2`, so `-PvgBaseUrl=http://10.0.2.2:<port>` points at a server on your computer:

- The local decision Worker: start it on your machine and use its port.
- The stub server of this repository, which serves a fixture:

  ```sh
  node ../../tools/stub-server.mjs --port 8787 --fixture force_update
  ```

  Switch the answer without restarting: `curl 'http://localhost:8787/__set?fixture=maintenance'`, then bring the app to the foreground. A foreground check follows the cache TTL of the last response (300 seconds for the force update fixture), so build with `-PvgForceCheckOnStart=true` to fetch on every activity start while you try this.

Use an emulator you start yourself for this, and shut it down afterwards.

## Build against the published artifacts

`./gradlew assembleDebug -PuseMavenLocal=true` replaces the composite build with the artifacts in `~/.m2`. Run `./gradlew publishToMavenLocal` in `../../android` first. It proves the POMs resolve.

## Instrumented smoke

`scripts/smoke.sh` starts `../../tools/stub-server.mjs` on a free port, runs `connectedDebugAndroidTest` against it and stops the stub on exit. Two cases, each on the View activity and the Compose activity: the force update card shows its title and button over the dimmed app and survives a tap on the scrim and back; after the stub is switched to `ok` and the app returns to the foreground, the home content shows.

```sh
ANDROID_SERIAL=emulator-5554 scripts/smoke.sh             # debug build
ANDROID_SERIAL=emulator-5554 scripts/smoke.sh --minified  # release type "smokeRelease" with R8 on
```

Set `ANDROID_SERIAL` to an emulator you started yourself; with several devices attached Gradle runs on all of them. `--minified` signs with the debug key and allows cleartext HTTP (`app/src/smokeRelease`); it needs no `consumer-rules.pro` from the SDK. The smoke prints the `User-Agent` the stub saw.
