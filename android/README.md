<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/header-dark.svg">
  <img alt="VersionFloor" src="../assets/header-light.svg" width="360">
</picture>

# VersionFloor for Android

## What it does

Force update, soft update and maintenance mode for Flutter, React Native, iOS and Android.

The server decides; the SDK asks it, caches the answer and shows the screen. It never compares versions on the device.

## Requirements

- Kotlin 2.1 or later and `minSdk` 23 or higher.
- The `INTERNET` permission in your manifest.
- The core artifact needs `compileSdk` 34 or higher. The Jetpack Compose module needs `compileSdk` 36.

## Install

```kotlin install
dependencies {
    implementation("com.versionfloor:versionfloor:0.1.1")
    // Only for Jetpack Compose apps that want the `VersionFloor { }` gate:
    implementation("com.versionfloor:versionfloor-compose:0.1.1")
}
```

The core artifact depends on `kotlinx-coroutines`, `androidx.lifecycle:lifecycle-process` and the Kotlin standard library only.

## Configure with your app keys

Configure once, in `Application.onCreate`. This does no disk or network work on the calling thread. The testing key is used in debug builds (`BuildConfig.DEBUG`) and the production key in release builds. `BuildConfig` needs `buildFeatures { buildConfig = true }` in the module build file, and your manifest must name the class (`android:name=".MyApp"` on `<application>`). The app keys are public identifiers, not secrets. Your app has one key for Testing and one for Production, both on the Install tab. Store builds use Production.

```kotlin source="sdks/examples/android/app/src/main/kotlin/com/versionfloor/example/QuickstartSnippets.kt#configure"
import android.app.Application
import com.versionfloor.VersionFloor
import com.versionfloor.ui.VersionFloorPresenter

class MyApp : Application() {
  override fun onCreate() {
    super.onCreate()
    VersionFloor.configure(
      this,
      if (BuildConfig.DEBUG) "<YOUR_TESTING_APP_KEY>" else "<YOUR_PRODUCTION_APP_KEY>",
    )
    // Draws the default screens over View activities; without it the SDK stays headless.
    VersionFloorPresenter.attach(this)
  }
}
```

Without `VersionFloorPresenter.attach` the SDK stays headless: it checks and publishes decisions but draws nothing.

## Add the gate UI

### Views

`attach` in the snippet above shows the default screens as dialog cards over the dimmed, resumed activity. Force update and maintenance cannot be dismissed: back and a tap outside do nothing. To change the theme or replace one screen, see "Views theme" below.

### Jetpack Compose

Wrap the app content. The gate draws the screens itself, so the presenter skips that activity.

```kotlin source="sdks/examples/android/app/src/main/kotlin/com/versionfloor/example/QuickstartCompose.kt#compose"
class MainActivity : ComponentActivity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    setContent {
      VersionFloor {
        MyContent()
      }
    }
  }
}
```

## Verify the first check

Run a debug build with the testing key. The Install tab of your app changes from "Waiting for the first check" to "First check received" within a few seconds. To see a screen, publish a force update rule that matches your version to Testing.

## Custom UI with the headless API

```kotlin source="sdks/examples/android/app/src/main/kotlin/com/versionfloor/example/QuickstartSnippets.kt#headless"
val current = VersionFloor.decision.value // StateFlow<Decision>
val fresh = VersionFloor.check(force = true) // suspend, never throws
```

From Java, use the callbacks described under "Java callbacks" below. `Decision.status` is `OK`, `SOFT_UPDATE`, `FORCE_UPDATE` or `MAINTENANCE`; `Decision.source` is `NETWORK`, `CACHE`, `STALE_CACHE` or `FALLBACK`. `VersionFloor.openStore()` and `openMaintenanceLink()` open the URLs of the current decision (a Play URL opens `market://` first and falls back to `https`). `dismissSoftUpdate()` hides a soft update and `reset()` clears the stored record.

## Links

- [Quickstart](https://versionfloor.com/docs/quickstart/android/)
- [Playground](https://versionfloor.com/playground/): try a decision without an app.
- [Licence](https://github.com/Version-Floor/sdks/blob/main/LICENSE): MIT.
- [Changelog](https://github.com/Version-Floor/sdks/blob/main/android/CHANGELOG.md)
- [Privacy](https://github.com/Version-Floor/sdks/blob/main/PRIVACY.md): what a check sends and stores.

## Set up with a coding agent

Paste this prompt into your own coding agent. It installs the SDK and tells you what it changed, and it never needs a secret key.
Replace both key placeholders with the keys shown on the Install tab of your app, or copy the prompt from the Install tab with your keys already filled in.

```text
Add VersionFloor force update to this Android app.

Facts about VersionFloor (do not change them):
- The server decides everything. The app never compares versions and never contains update rules. Do not write any version comparison, parsing or "is outdated" logic. The SDK reads the app version and build itself: do not pass or hardcode a version unless a step below says so. Let the SDK show its own screens.
- App keys are public identifiers and are safe in the app. Use the two keys below. Never ask me for, write down or search for a key that starts with vf_sec_; the SDK does not need it.
- The testing key is for debug builds and the production key for store builds, chosen by build mode in the snippet below.

This app in VersionFloor: iOS bundle ID not set, App Store ID not set, Android package not set. If this project's identifiers differ, stop and ask me before changing anything.

Steps:
1. Read the quickstart for Android: https://versionfloor.com/docs/quickstart/android/ . If you cannot fetch it, use the snippet here and the README inside the installed package.
2. Install:
implementation("com.versionfloor:versionfloor:0.1.1")
3. Initialize exactly as below. Keep both keys; do not merge them into one.
import android.app.Application
import com.versionfloor.VersionFloor
import com.versionfloor.ui.VersionFloorPresenter

class MyApp : Application() {
  override fun onCreate() {
    super.onCreate()
    VersionFloor.configure(
      this,
      if (BuildConfig.DEBUG) "<YOUR_TESTING_APP_KEY>" else "<YOUR_PRODUCTION_APP_KEY>",
    )
    // Draws the default screens over View activities; without it the SDK stays headless.
    VersionFloorPresenter.attach(this)
  }
}
4. BuildConfig needs buildFeatures { buildConfig = true } in the module build file, and your manifest must name the class (android:name=".MyApp" on <application>). In a Jetpack Compose app, also add com.versionfloor:versionfloor-compose:0.1.1 and wrap your content in VersionFloor { ... } (import com.versionfloor.compose.VersionFloor). The gate draws the screens itself and the presenter skips that activity.
5. Do not call the VersionFloor decision API yourself with these keys, for example with curl. It would register a first check although no app ran.
6. Verify: run the project's type-check or build and fix errors you caused. Then run the app in a debug build on a simulator or emulator, so the SDK makes its own first check.
7. Tell me the files you changed, anything you were unsure about, and that the first check shows under Install in the VersionFloor dashboard, as "Testing" (debug builds).
Leave the changes uncommitted. Work on a new branch only if I ask.
```

## Views theme

```kotlin
VersionFloorPresenter.attach(
    this,
    VersionFloorUi.Builder()
        .theme(VersionFloorTheme(logo = getDrawable(R.drawable.logo)))
        .build(),
)
```

## Java callbacks

The callbacks run on the main thread:

```java
VersionFloor.check(decision -> { /* ... */ });
ListenerHandle handle = VersionFloor.addDecisionListener(decision -> { /* ... */ });
handle.remove();
```

## Options

Build them with `VersionFloorOptions.Builder` and pass them to `configure`.

| Option | Default | Meaning |
| --- | --- | --- |
| `baseUrl` | production host (`https://check.versionfloor.com`) | Decision API host. An empty string uses the default |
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

The same in all four SDKs:

- Fresh cache: used, no request. The cache is bound to app key, platform, version and build.
- No cache and the request fails: `ok`. The app keeps working.
- Cache expired and the request fails: a cached force update or maintenance stays for its stale window (`STALE_CACHE`), then `ok`. A cached soft update or `ok` becomes `ok`.
- Malformed response or unknown status: a failed request, or `ok` for an unknown status.
- Any internal error is caught, the decision is `ok`, and the error goes to `onError`.
- One retry after 500 ms on a network error or 5xx, none on 4xx.

## Privacy

A check sends platform, version, build, locale and `os_version` (`Build.VERSION.RELEASE`), plus the header `X-VersionFloor-SDK`. The SDK sets no `User-Agent`, creates no device, user or install identifier, and stores the last decision and the soft update dismissals in `SharedPreferences` (`reset()` removes them). The AAR ships no privacy manifest. Details and the Google Play Data safety guidance: [PRIVACY.md](https://github.com/Version-Floor/sdks/blob/main/PRIVACY.md).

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
- Publishing uses `com.vanniktech.maven.publish` against the Central Portal. Signing is applied only when `signingInMemoryKey` is set, so local builds need no key. Uploading runs from `.github/workflows/publish-android.yml` only.
- The example app is in `../examples/android`; `scripts/smoke.sh` runs its instrumented smoke on an emulator.
