# Native Android SDK

Kotlin library `dev.versionfloor` (placeholder Maven group), minSdk 23. The core and the View-based default UI are in `versionfloor/`, the Compose gate in `versionfloor-compose/`. `examples/android` is a sample app that builds against both.

```sh
./gradlew test lint apiCheck   # unit tests (JVM and Robolectric), lint, public API check
./gradlew apiDump              # rewrite versionfloor/api/versionfloor.api after an intended API change
```

The scenario runner reads `../contract/scenarios` and `../contract/fixtures` (system property `versionfloor.contract.dir`, set in `versionfloor/build.gradle.kts`).

Show the default screens over View activities by calling `VersionFloorPresenter.attach(application)` after `VersionFloor.configure`; without it the SDK stays headless. Compose apps wrap their content in `VersionFloor { }`.
