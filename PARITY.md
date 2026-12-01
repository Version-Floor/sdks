# Parity checklist

Cell values: `todo`, `done` or `n/a` with a reason. An SDK is at parity when every row is `done` or `n/a` (06 section 6.1 of the plan). All cells start as `todo`.

## Capabilities (06 section 3)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| configure(appKey, options) | done | done | done | done |
| Option baseUrl | done | done | done | done |
| Option appVersion | done | done | done | done |
| Option buildNumber | done | done | done | done |
| Option locale | done | done | done | done |
| Option requestTimeout (default 5 s) | done | done | done | done |
| Option autoCheck (default true) | done | done | done | done |
| Option enabled (default true) | done | done | done | done |
| Option holdUntilFirstDecision (default false) | done | done | done | done |
| Option logLevel (default warning) | done | done | done | done |
| Option onError | done | done | done | done |
| check with force | done | done | done | done |
| Concurrent check calls share one request | done | done | done | done |
| Current decision | done | done | done | done |
| Change stream | done | done | done | done |
| Action openStore | done | done | done | done |
| Action dismissSoftUpdate | done | done | done | done |
| Action openMaintenanceLink | done | done | done | done |
| Action reset | done | done | done | done |
| Gate component | done | done | done | done |
| Theming | done | done | done | done |
| Per-state custom builders | done | done | done | done |
| Decision field status | done | done | done | done |
| Decision field source | done | done | done | done |
| Decision field shouldPrompt | done | done | done | done |
| Decision field update | done | done | done | done |
| Decision field maintenance | done | done | done | done |
| Decision field revision | done | done | done | done |
| Decision field ruleId | done | done | done | done |
| Decision field fetchedAt | done | done | done | done |

## Rules (06 sections 4 and 5)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| Trigger: on configure when autoCheck | done | done | done | done |
| Trigger: every transition to foreground | done | done | done | done |
| Trigger: timer of ttl_seconds while a maintenance screen is visible | done | done | done | done |
| Exactly one retry after 500 ms on network error, timeout or 5xx, none on 4xx or 429 | done | done | done | done |
| Initial decision ok with source fallback | done | done | done | done |
| holdUntilFirstDecision in the gate component with its 2 second cap | done | done | done (the UIKit presenter sits on top of content it does not own: n/a, 06 section 4) | done (Compose gate); View presenter: n/a, it sits on top of content it does not own (06 section 4) |
| reset() clears the record including dismissals | done | done | done | done |
| HTTP cache bypass | done | todo | done | done |
| X-VersionFloor-SDK header | done | done | done | done |
| os_version request parameter (sent on every check, platform OS version string, not in the cache request key, no override option) | done | done | done | done |
| Main-thread delivery | done | done | done | done |
| Never throws | done | done | done | done |
| URL scheme allowlist (https, itms-apps, market) | done | done | done | done |
| Default screen: force update | done | done | done | done (dialog card over the dimmed app, TASK-094) |
| Default screen: maintenance | done | done | done | done (dialog card over the dimmed app, TASK-094) |
| Default screen: soft update | done | done | done | done |
| Screen reader labels | done | done | done | done |
| Dynamic text size | done | done | done | done |
| Right-to-left layout | done | todo | done | done |
| Touch target minimum (44 pt, 48 dp) | done | done | done | done |

## Scenario groups (06 section 6.2)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| Scenarios: normal responses for each status | done | done | done | done |
| Scenarios: unsupported and boundary versions | done | done | done | done |
| Scenarios: scheduled rule transition through ttl_seconds | done | done | done | done |
| Scenarios: maintenance start, polling and recovery | done | done | done | done |
| Scenarios: maintenance with force update pending | done | done | done | done |
| Scenarios: network error, timeout, 429 and 5xx with and without cache | done | done | done | done |
| Scenarios: stale window boundaries for force and maintenance | done | done | done | done |
| Scenarios: cache expiry | done | done | done | done |
| Scenarios: app version change | done | done | done | done |
| Scenarios: clock rollback | done | done | done | done |
| Scenarios: malformed and hostile responses | done | done | done | done |
| Scenarios: soft update dismissal and re-prompt | done | done | done | done |
| Scenarios: localization passthrough | done | done | done | done |
| Scenarios: platform field differences (build absent) | done | done | done | done |

## Budgets (06 section 8)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| Main-thread work at configure under 5 ms, no synchronous disk or network IO | todo | todo | todo | todo |
| Added size (Android core AAR under 150 KB, iOS under 300 KB, React Native under 30 KB minified, Flutter Dart only) | done | done | todo | done |
| One request per check, response under 2 KB | todo | todo | todo | todo |
| Zero third-party runtime dependencies in the native cores | todo | todo | done | done |

## Flutter notes

- `os_version`: the SDK sends the first 32 characters of the trimmed `Platform.operatingSystemVersion`, read behind an injectable reader. Confirmed on 2026-11-29 from the example app of TASK-060, read from the request query received by a local capture server:
  - iOS (simulator, iOS 26.0): `NSProcessInfo operatingSystemVersionString`, sent as `os_version=Version 26.0 (Build 23A343)` (27 characters).
  - Android (emulator, API 35 `google_apis_playstore` arm64): the system property `ro.build.display.id`, sent as `os_version=AP31.240517.022`, the same value as `adb shell getprop ro.build.display.id`; `ro.build.version.release` on that image is `15`, which is not what is sent. The runtime returns null when the property is empty, which the SDK treats as omitted.
- Response size rule: a body over 65,536 bytes is invalid (contract kit rule). It is not in 06 section 4 yet; the owner decision is open.
- Runtime dependencies use caret ranges, as a library must: `shared_preferences` `^2.5.4` keeps the Flutter 3.38 floor (2.5.6 needs Flutter 3.41).
- Size: the package is Dart only (`tool/check_package.dart` enforces it); the publish dry run reports a 37 KB compressed archive. Rows still `todo` for Flutter need a measurement (configure under 5 ms, request size).
- Back handling: the scope sits above the `Navigator`, where `PopScope` has no route to register with. It consumes Android back through a `WidgetsBindingObserver`, tells the platform it handles back with `NavigationNotification`, and registers a `PopEntry` with `canPop` false on the top route of every host Navigator, so back pops no host route under a screen (tests in `test/ui/version_floor_scope_test.dart`). Checked on the API 35 emulator: back leaves the force update screen in the foreground.
- Foreground trigger: `VersionFloor` itself listens for resume (an `AppLifecycleListener` registered in a microtask after `configure`, so headless apps get it too); the scope only pauses the maintenance timer while the app is hidden or paused. Under a blocking screen the host is wrapped in `ExcludeFocus`, so keyboard input no longer reaches it.
- `VersionFloor.instance.cacheTtl` and `firstResolved` are extra getters the scope needs (TTL of the last response, first check finished); they are not part of the cross-SDK surface.
- Default screens (TASK-094, D-83): force update, maintenance and soft update share one card over a dim `ModalBarrier` scrim (not dismissible), the app visible behind and inert; texts scroll inside the card, which stays inside the safe area. Tests: scrim tap on both blocking states and card bounds at text scale 2.0.

## iOS notes

- `os_version` is `ProcessInfo.operatingSystemVersion` as `major.minor`, plus `.patch` when it is not 0 (for example `17.4`, `17.4.1`), read behind an injectable reader; the same text as `UIDevice.current.systemVersion`.
- `holdUntilFirstDecision` is honored by `VersionFloorView` and the `.versionFloor()` modifier (empty system background view for up to 2 seconds). `VersionFloorPresenter` ignores it: n/a, it sits on top of content it does not own (06 section 4).
- UI (TASK-066): SwiftUI `VersionFloorView` and `.versionFloor()`, UIKit `VersionFloorPresenter.attach(to:)` hosting the same views in an overlay window; custom builders return `AnyView`. Checked on an iOS 26.0 simulator against the stub server (force update in both modes, maintenance at the largest accessibility size, soft update). VoiceOver and right-to-left were hosted without crash in tests but not listened to or looked at on a device.
- Dialogs (TASK-094, D-83): all three default screens are one `VFDialog`, a centered card (max width 400, 24 pt margin) over a 54 percent black scrim that swallows taps; long text or the largest accessibility size scrolls inside the card, which is capped to the safe area. Checked on an iOS 26 simulator (force update and maintenance, default and `accessibility-extra-extra-extra-large`, app visible behind) and by XCUITest: a scrim tap leaves both blocking dialogs up and the host button unhittable, in modifier and presenter mode; a unit test hit-tests the scrim. Dark mode and VoiceOver were not looked at.
- While a blocking screen shows, `VersionFloorView` disables the host content (`.disabled`), which also takes it out of keyboard focus. Not tried with a hardware keyboard; the soft update card does not disable the host content, and UIKit host content under `VersionFloorPresenter` is not covered.
- `swift test` needs macOS only because the manifest also declares `.macOS(.v12)`; macOS is not a supported consumer platform.
- Privacy and release (TASK-067): `PrivacyInfo.xcprivacy` ships as a package resource (no tracking, no collected data, zero required-reason API uses), `xcodebuild docbuild` succeeds with every public symbol documented (`ios/scripts/undocumented-symbols.sh`), `examples/ios/scripts/ui-smoke.sh` runs 3 XCUITest cases on a throwaway simulator, and `.github/workflows/release-ios.yml` creates a GitHub Release only when `SDK_PUBLISH_ENABLED` is `true`.
- Rows still `todo` need a measurement (configure under 5 ms, added size, request and response size).

## React Native notes

- `os_version`: the SDK sends `Platform.Version` on iOS (a string, `constants.osVersion`) and `Platform.constants.Release` on Android (a string such as `14`; `Platform.Version` is the API level there). Both read in `react-native@0.77.3` sources on 2026-12-01 (`Platform.ios.js`, `Platform.android.js`); a value that is not a non-empty string is omitted. Not yet observed on a running device or simulator.
- Size (TASK-064): `scripts/check-size.mjs` bundles `src/index.ts` minified with esbuild 0.28.2 (react, react-native and the optional peers external) and printed 24,673 bytes against the 30,720 limit and exits 1 with the limit lowered to 20,000 (shown once, then restored). Other budget rows stay `todo`.
- Bare app proof (TASK-064): the default path was taken, `examples/react-native` (community CLI, React Native 0.77.3, `react-native-device-info` 15.0.2, AsyncStorage 2.2.0, config in `src/config.ts`). Both native projects build (Android `assembleDebug` and `assembleRelease`, iOS `xcodebuild` Debug for an iOS 26.0 simulator). Against the stub server the force update screen showed on the Android API 35 emulator and the iOS 26.0 simulator. The app has no Expo module, so version and build can only come from `react-native-device-info`: the stub logged `?platform=android&version=1.0&build=1&locale=en-US&os_version=15` and `?platform=ios&version=1.0&build=1&locale=en-TR&os_version=26.0`, equal to the native `versionName`/`versionCode` and the Xcode marketing version and build. The packed tarball (`pnpm pack`) was unpacked into a copy of the bare app outside the workspace: `tsc --noEmit` resolved the types from `lib/typescript` of the tarball and `react-native bundle` (Metro 0.81.5, iOS) succeeded.
- Optional peers: Metro drops an unresolved optional dependency from a module's dependency map and shifts the index of later requires in the same file, so the SDK keeps one optional `require` per file (`src/adapters/load*.ts`), run when that file loads. A `require` of a missing module made later, outside the module load that Metro guards, was reported as a fatal error: the first bare iOS run covered the screen with a red box. With the require at file load the red box is gone on iOS; in a bare dev build each missing Expo module (`expo-application`, `expo-localization`) still logs "Requiring unknown module undefined" (LogBox badge on Android), which the SDK catches. The Android release build (`assembleRelease`, Hermes) without those modules started, logged no fatal error and showed the screen. The dev-only log is not avoidable from the SDK: Metro raises it for any unresolved optional require.
- Maestro smoke (TASK-064): `examples/expo/scripts/smoke.sh android` and `smoke.sh ios` passed on an own API 35 emulator and an iOS 26.0 simulator (development build, `force_update` then `ok`), and left no stub or Metro process. The script requires `ANDROID_SERIAL` or `SIM_UDID`. The foreground check follows the cache TTL (300 s), so the script starts the stub with `--ttl 2`. On iOS the flow closes the dev menu that the development client shows on first launch.
- The provider, hook and screens use React Native core components only. All three screens are a centered card (max width 400, scrolls inside, never taller than the safe area) over a dim scrim in a transparent `Modal` (D-83, TASK-094); the app stays visible behind. Blocking dialogs have no close control, `onRequestClose` and a scrim tap do nothing; the soft dialog maps back to `dismissSoftUpdate()`. Custom render props are drawn inside the same card.
- The foreground trigger lives in the core (`AppState` listener added by `configure`), so it also runs without the provider; the provider only pauses maintenance polling while the app is in the `background` state.
- Device checks (Expo Go 54, Android API 35 emulator and iOS 26.0 simulator, 2026-12-02): the force update, maintenance and soft update screens render on both; on Android back leaves the blocking screens up and a font scale of 2.0 keeps them readable (this backs `Dynamic text size`, checked on Android only).
- Default screens: confirmed visually on both platforms in light mode only. Dark mode, a development build, tablets and landscape were not tried.
- Dialog layout (TASK-094): `examples/expo` development build on an own API 35 emulator and iOS 26.0 simulator, force update and maintenance at default and the largest font scale (Android 2.0, iOS accessibility XXXL): card over the dimmed app, no clipping, content scrolls. Jest asserts the transparent `Modal`, the app still mounted behind and that a scrim press and a back request leave both blocking states up; the Maestro smoke taps the scrim (and presses back on Android) in both states. The iOS card sits in `SafeAreaView`, which RN 0.81 and later mark deprecated (dev-only warning; Android does not use it). At XXXL a long word such as "required" breaks across lines.
- Screen reader labels: roles and labels are asserted in Jest tests (including the soft dialog label); the screens were not read with VoiceOver or TalkBack.
- Right-to-left layout stays `todo`: the styles use no left or right values, but no RTL locale was run on a device.
- `useVersionFloor()` has no provider requirement: outside one it returns the `ok` fallback decision.
- HTTP cache bypass stays `todo`: the SDK sends no cache header and relies on the server's `Cache-Control: no-store` (04 section 5.1). Not checked on a device for the iOS or Android network stack.
- `requestTimeout` is in milliseconds (JavaScript convention); `reset()` and `dismissSoftUpdate()` resolve to `undefined`.

## Android notes

- `os_version` is `Build.VERSION.RELEASE` (for example `14`) behind an injectable reader, trimmed, cut to 32 characters and omitted when empty.
- `openStore()` and `openMaintenanceLink()` check the scheme allowlist and call the real opener (TASK-069): a Play URL (`https://play.google.com/store/apps/details?id=...`) tries `market://details?id=...` first and falls back to the `https` URL when no handler exists; other URLs open as given. The intent starts from the application context with `FLAG_ACTIVITY_NEW_TASK`.
- The decision request carries `Pragma: no-cache` and `Cache-Control: no-cache`, added by `HttpURLConnection` for `useCaches = false`; `X-VersionFloor-SDK` is the only header the SDK sets.
- `apiCheck` uses the binary-compatibility-validator plugin, which does not see AGP 9 built-in Kotlin yet, so `android.builtInKotlin=false` and `android.newDsl=false` are set in `gradle.properties` (both are removed in AGP 10).
- Loopback client tests use a small `ServerSocket` server: the JDK `HttpServer` is not visible to Android unit-test compilation.
- Default UI (TASK-069): `VersionFloorPresenter.attach(application, ui)` shows non-cancelable dialogs on the resumed activity (all three are a centered card over the dimmed app since TASK-094 and D-83; force update and maintenance are not cancelable and ignore back and outside taps, a custom view factory for them still replaces the whole presentation full screen). A dialog is dismissed when its activity pauses and shown again on the next resumed activity, so recreation re-shows it. Back and outside tap on the soft dialog act as the secondary button. The screens are built from platform views only (no string or other resources, `resourcePrefix` is `vf_`).
- Foreground trigger: the presenter observes `ProcessLifecycleOwner` `ON_START` and calls `check()`; the Compose gate registers the same observer, so a Compose-only app without `attach` also re-checks (a second `check()` shares the running request or the cache). Maintenance polling runs in a coroutine on the main thread while the maintenance screen is visible, every `cache.ttl_seconds` of the last response.
- `holdUntilFirstDecision` is honored by the Compose gate `VersionFloor { }` only (empty box in the host background color, released at the first resolution, at a non-ok decision or after 2 seconds). It has no effect on the View presenter; that is recorded as n/a in the row above.
- `:versionfloor-compose` has no Material dependency: the default screens use `foundation` and read colors from the host activity theme (`colorBackground`, `textColorPrimary`, `colorPrimary` then `colorAccent`), like the View screens. The gate marks its activity as a host through `@VersionFloorInternalApi` members of `VersionFloorPresenter`, so the presenter skips it. Those members, `VersionFloor.firstResolved`, `cacheTtlSeconds()`, `holdUntilFirstDecision()` and `report()` are the extra surface the Compose module needs; they are not part of the cross-SDK surface.
- `lifecycle` is pinned to 2.9.4 (was 2.11.1): `lifecycle-runtime-compose` 2.11.x needs `compileSdk` 37, which would force every app that uses the Compose module to compile against 37. Compose is pinned to 1.10.6 and activity-compose to 1.12.4 for the same reason; with them the Compose module needs `compileSdk` 36 (activity-compose 1.12.4), which is what the apps that use it must compile against. `ObsoleteLintCustomCheck` is disabled because the lifecycle 2.9.4 lint jar targets an older Kotlin analysis API.
- Publishing and release checks (TASK-070): `com.vanniktech.maven.publish` 0.37.0 (Central Portal, signing only when `signingInMemoryKey` is set) and Dokka 2.3.0 on both modules; `publishToMavenLocal` writes `.aar`, `.pom`, `.module`, sources and javadoc jars per artifact. The core POM lists `kotlinx-coroutines-core` (compile), `kotlin-stdlib` (compile) and `lifecycle-process` (runtime). Dokka fails on an undocumented public declaration and is part of `check`. `checkAarSize` is part of `check`: the release AAR of `:versionfloor` measured 149,984 bytes on 2026-12-02 (limit 153,600, unminified), so the size row is done.
- Instrumented smoke: `examples/android/scripts/smoke.sh` runs 2 UiAutomator cases (force update on the View activity and on the Compose activity, back keeps the screen, switching the stub to `ok` and returning to the foreground shows the home content) in debug and with `--minified` (R8 build type `smokeRelease`). The app is forced to fetch on every activity start in these runs (`-PvgForceCheckOnStart=true`): the foreground check follows the cache TTL (300 s for the force update fixture), so without it the switched fixture would not show for five minutes. No `consumer-rules.pro` was needed.
- Not established for Android: `Concurrent check calls share one request` also swallows a forced check that arrives while a normal check is running (the forced call returns that check's cached result). Seen in the smoke when the foreground trigger and a forced check started together; the example queues its forced check behind the normal one. Whether a forced call should start its own request is a TASK-068 question for the owner.
- Not checked on a device or emulator in this task (instrumented smoke is TASK-070): the example app was only built (`assembleDebug`).
