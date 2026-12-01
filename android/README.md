# Native Android SDK

Kotlin library `dev.versionfloor` (placeholder Maven group), minSdk 23. The core is in `versionfloor/`; the default UI and the Compose module follow in TASK-069 and TASK-070.

```sh
./gradlew test lint apiCheck   # unit tests (JVM and Robolectric), lint, public API check
./gradlew apiDump              # rewrite versionfloor/api/versionfloor.api after an intended API change
```

The scenario runner reads `../contract/scenarios` and `../contract/fixtures` (system property `versionfloor.contract.dir`, set in `versionfloor/build.gradle.kts`).
