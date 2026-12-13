<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/header-dark.svg">
  <img alt="VersionFloor" src="../assets/header-light.svg" width="360">
</picture>

# VersionFloor for Android

Force update, soft update and maintenance screens for Android apps. The server decides; the SDK never compares versions. Kotlin 2.1 or later, `minSdk` 23.

The SDK is not published yet. The group `com.versionfloor` is the reversed domain `versionfloor.com` (D-90), and the host below is a placeholder.

## Install

```kotlin
dependencies {
    implementation("com.versionfloor:versionfloor:0.1.0")
    // Only for Jetpack Compose apps that want the `VersionFloor { }` gate:
    implementation("com.versionfloor:versionfloor-compose:0.1.0")
}
```

The core artifact depends on `kotlinx-coroutines`, `androidx.lifecycle:lifecycle-process` and the Kotlin standard library only. The Compose module needs `compileSdk` 36 (activity-compose 1.12.4). The app needs the `INTERNET` permission.

## Quickstart

Configure once, in `Application.onCreate`. This does no disk or network work on the calling thread.

```kotlin
class App : Application() {
    override fun onCreate() {
        super.onCreate()
        VersionFloor.configure(this, "vf_pub_...")
        VersionFloorPresenter.attach(this) // default screens over View activities
    }
}
```

Without `VersionFloorPresenter.attach` the SDK stays headless: it checks and publishes decisions but draws nothing.

### Views

`attach` shows the default screens as dialog cards over the dimmed resumed activity. Force update and maintenance cannot be dismissed: back and a tap outside do nothing. Pass a `VersionFloorUi` to change the theme or replace one screen:

```kotlin
VersionFloorPresenter.attach(
    this,
    VersionFloorUi.Builder()
        .theme(VersionFloorTheme(logo = getDrawable(R.drawable.logo)))
        .build(),
)
```

### Jetpack Compose

Wrap the app content. The gate draws the screens itself, so the presenter skips that activity.

```kotlin
setContent {
    VersionFloor {
        MyApp()
    }
}
```

### Headless

```kotlin
val decision = VersionFloor.decision.value          // StateFlow<Decision>
val fresh = VersionFloor.check(force = true)        // suspend, never throws
```

From Java, use the callbacks, which run on the main thread:

```java
VersionFloor.check(decision -> { /* ... */ });
ListenerHandle handle = VersionFloor.addDecisionListener(decision -> { /* ... */ });
handle.remove();
```

`Decision.status` is `OK`, `SOFT_UPDATE`, `FORCE_UPDATE` or `MAINTENANCE`; `Decision.source` is `NETWORK`, `CACHE`, `STALE_CACHE` or `FALLBACK`. `VersionFloor.openStore()` and `openMaintenanceLink()` open the URLs of the current decision (a Play URL opens `market://` first and falls back to `https`). `dismissSoftUpdate()` hides a soft update and `reset()` clears the stored record.

## Options

Build them with `VersionFloorOptions.Builder` and pass them to `configure`.

| Option | Default | Meaning |
| --- | --- | --- |
| `baseUrl` | production host (placeholder) | Decision API host. An empty string uses the default |
| `appVersion` | `versionName` of the package | Version sent to the server |
| `buildNumber` | `versionCode` of the package | Build sent to the server |
| `locale` | device locale | Locale sent to the server |
| `requestTimeoutMillis` | 5000 | Per request, in milliseconds |
| `autoCheck` | `true` | One check when `configure` is called |
| `enabled` | `true` | When `false` there is no network call and the decision stays `ok` |
| `holdUntilFirstDecision` | `false` | Compose gate only: empty box until the first decision, at most 2 seconds |
| `logLevel` | `WARNING` | Logging through `android.util.Log` |
| `onError` | none | Called on the main thread with every failure the SDK swallows |

## Failure behavior

The same in all four SDKs ([plan 05, section 12](../../docs/plan/05-SECURITY-AND-RELIABILITY.md#failure-behavior)):

- Fresh cache: used, no request. The cache is bound to app key, platform, version and build.
- No cache and the request fails: `ok`. The app keeps working.
- Cache expired and the request fails: a cached force update or maintenance stays for its stale window (`STALE_CACHE`), then `ok`. A cached soft update or `ok` becomes `ok`.
- Malformed response or unknown status: a failed request, or `ok` for an unknown status.
- Any internal error is caught, the decision is `ok`, and the error goes to `onError`.
- One retry after 500 ms on a network error or 5xx, none on 4xx.

## Privacy

A check sends platform, version, build, locale and `os_version` (`Build.VERSION.RELEASE`), plus the header `X-VersionFloor-SDK`. The SDK sets no `User-Agent`, creates no device, user or install identifier, and stores the last decision and the soft update dismissals in `SharedPreferences` (`reset()` removes them). The AAR ships no privacy manifest. Details and the Google Play Data safety guidance: [PRIVACY.md](../PRIVACY.md).

## ProGuard and R8

The library needs no consumer rules. `examples/android` builds a release variant with R8 minification on (`smokeRelease`) and runs the instrumented smoke against it; it passes without a `consumer-rules.pro`, so none ships. The example's own `proguard-smoke.pro` keeps only `kotlin`, `kotlinx.coroutines` and `androidx.tracing`, which the test APK shares with the app; the SDK classes are minified.

## Development

```sh
./gradlew test lint apiCheck check   # unit tests, lint, public API check, AAR size, Dokka
./gradlew apiDump                    # rewrite the api files after an intended API change
./gradlew dokkaGenerateHtml          # HTML docs; fails on an undocumented public declaration
./gradlew publishToMavenLocal        # dry run of publishing, into ~/.m2
```

- `check` includes `checkAarSize`: the release AAR of `:versionfloor` must stay at or below 153,600 bytes (150 KB). It prints the size.
- The scenario runner reads `../contract/scenarios` and `../contract/fixtures` (system property `versionfloor.contract.dir`).
- Publishing uses `com.vanniktech.maven.publish` against the Central Portal. Signing is applied only when `signingInMemoryKey` is set, so local builds need no key. Uploading is TASK-073 and runs from `.github/workflows/publish-android.yml` only.
- The example app is in `../examples/android`; `scripts/smoke.sh` runs its instrumented smoke on an emulator.
