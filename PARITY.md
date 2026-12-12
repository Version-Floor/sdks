# Parity checklist

Cell values: `todo`, `done` or `n/a` with a reason. An SDK is at parity when every row is `done` or `n/a` (06 section 6.1 of the plan). Cells still `todo` are waiting for the budget measurements and the device checklist of TASK-072 (items 4, 6 and 7).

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
| Host can construct Decision, update, maintenance and link models (previews and tests, D-102) | done (`const` constructors, test `public_models_test.dart`) | done (exported types, test `publicModels.test.ts`) | done (public initializers, 3d1d30c) | done (public constructors in the `apiCheck` dump; built from another module in Compose `GateTest`) |

## Rules (06 sections 4 and 5)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| Trigger: on configure when autoCheck | done | done | done | done |
| Trigger: every transition to foreground | done | done | done (core, `UIApplication.willEnterForegroundNotification`; headless apps included) | done |
| Trigger: timer of ttl_seconds while a maintenance screen is visible | done | done | done | done |
| Exactly one retry after 500 ms on network error, timeout or 5xx, none on 4xx or 429 | done | done | done | done |
| Initial decision ok with source fallback | done | done | done | done |
| holdUntilFirstDecision in the gate component with its 2 second cap | done | done | done (the UIKit presenter sits on top of content it does not own: n/a, 06 section 4) | done (Compose gate); View presenter: n/a, it sits on top of content it does not own (06 section 4) |
| reset() clears the record including dismissals | done | done | done | done |
| HTTP cache bypass | done | done (server `Cache-Control: no-store`, see Open gaps) | done | done |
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
| Right-to-left layout | done | done (TASK-072: Arabic locale on Android emulator and iOS simulator, soft dialog) | done | done |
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
| Main-thread work at configure under 5 ms, no synchronous disk or network IO | done | done | done (median 0.60 ms after the fix, see Budgets measured) | done |
| Added size (Android core AAR under 150 KB, iOS under 400 KB added to an app (D-84), React Native under 30 KB minified, Flutter Dart only) | done | done | done: 366 KB added to a linked app after the reduction pass, under the 400 KB target of D-84 (see Budgets measured) | done |
| One request per check, response under 2 KB | done | done | done | done |
| Zero third-party runtime dependencies in the native cores | n/a: no native core, four packages of 06 section 7.1 | n/a: no native code, optional peers only | done | done |

### Budgets measured (TASK-072, 2026-12-02)

Audited commit b29fe2c plus the uncommitted working tree. Android image: AVD `task072b_api35` (Pixel 8, API 35 Google APIs Play Store, arm64-v8a), serial `emulator-5590`. iOS image: simulator `task072b-iphone` (iPhone 17, iOS 26.0 23A343). Host load average was 96 (1 minute) before the first set and 35 before the rerun; the Mac had other background work, so single values are noisy and the median of 10 is reported.

| Budget | SDK | Method | Number | Target | Result |
| --- | --- | --- | --- | --- | --- |
| configure main thread | Android native (View and Compose in one app) | `smokeRelease` build (R8), timestamps around `VersionFloor.configure` in `Application.onCreate`, 10 cold starts (force-stop, launch) | median 3.06 ms (rerun), 3.43 ms (first set at higher load); range 1.6 to 13.7 ms | under 5 ms | met, with outliers over 5 ms in 2 of 10 runs |
| configure main thread | Android StrictMode | disk read, disk write and network detection with `penaltyLog` around `configure`, 5 launches | 0 violations; a positive control (`File.exists` inside the window) logged 3 `DiskReadViolation` | none | met (cache storage and `SharedPreferences` are created lazily, `CacheStore.kt`) |
| configure main thread | iOS native (SwiftUI and UIKit presenter in one app) | Release build for the simulator, `DispatchTime` around `VersionFloor.configure` in `App.init`, 10 cold starts | median 5.55 ms (rerun), 6.13 ms (first set); range 5.3 to 8.8 ms | under 5 ms | MISSED before the fix (see next row) |
| configure main thread | iOS native after the fix (2026-12-02, simulator `task072c-iphone`, iOS 26.0) | same build, options built before the timer, only the `configure` call timed, 10 cold starts each, host load average 140 to 200 | before: median 6.14 ms (5.66 to 6.79); after: median 0.60 ms (0.52 to 0.83). Cause: `URLSession(configuration: .ephemeral)` was created eagerly inside `configure` and cost 5.7 ms on its first use in the process (a bare `URLSession(configuration: .ephemeral)` in the same app, no SDK, takes 5.33 ms; first `Bundle.main.infoDictionary` 0.22 ms, `Locale.preferredLanguages` 0.48 ms, `Task {}` 0.07 ms). The session is now built on first request, off the main thread (`URLSessionTransport`) | under 5 ms | met |
| configure main thread | Flutter | Android: release APK (arm64), `Stopwatch` around `VersionFloor.configure`; iOS: debug build (Flutter has no release or profile build for the simulator) | Android median 0.020 ms; iOS median 2.53 ms (debug, JIT) | under 5 ms | met; no sync IO by review (`SharedPreferencesAsync` is created on first use) |
| configure main thread | React Native bare | release build (Hermes), `performance.now()` around `VersionFloor.configure` (JS thread, not the native main thread) | Android median 0.49 ms; iOS median 0.31 ms | under 5 ms | met; no sync IO by review (`LazyStorage` resolves on first use) |
| configure main thread | Expo | same method, release build | Android median 0.37 ms; iOS median 0.24 ms | under 5 ms | met |
| Size | Android core AAR | `./gradlew :versionfloor:checkAarSize` | 152,915 bytes (2026-12-02, after the phase 4 fixes) | under 153,600 | met (margin 685 bytes; the next core change may fail `checkAarSize`) |
| Size | iOS | `swift build -c release --triple arm64-apple-ios15.0 --sdk iphoneos`, `libtool -static` over the object files | 2,107,624 bytes (1,278,232 with `-gnone`, 1,194,512 also stripped; `size` text plus data 380 KB) | under 300 KB | not the size added to a linked app; see next row |
| Size | iOS added to an app (06 section 8 says "added size"), first measurement | Minimal SwiftUI app (one `Text`), `xcodebuild archive` Release, `generic/platform=iOS`, arm64, `CODE_SIGNING_ALLOWED=NO`, stripped executable in the archive; baseline project has no package dependency, the other adds the package, `VersionFloor.configure` and `.versionFloor()`. Not measured: App Thinning report (needs signing and export) | executable 72,752 bytes without, 513,632 with: +440,880 bytes (431 KB; `__text` 6 KB to 310 KB); zipped `.app` 9,222 to 186,511 bytes: +177 KB (a proxy, not the App Store figure); resource bundle adds 1 KB (privacy manifest) | under 300 KB | MISSED (431 KB stripped, 177 KB zipped) |
| Size | iOS added to an app, after the reduction pass (2026-12-02) | Same app and method, Xcode defaults (`-O`, `DEAD_CODE_STRIPPING=YES`, `STRIP_STYLE=all`, whole module); link map via `LD_GENERATE_MAP_FILE=YES`, symbols grouped by demangled name | before 513,176 bytes (`__text` 306 KB), after 447,376 (`__text` 230 KB): +374,624 bytes over the 72,752 baseline (366 KB); zipped `.app` 187,977 to 162,969 (+150 KB); with the app's own `-Osize`: 415,896 (+335 KB), zipped 164,227; with `-disable-reflection-metadata` in the app: 430,496 | under 300 KB | MISSED (366 KB at `-O`, 335 KB at `-Osize`) |
| Size | iOS breakdown before the pass (`__text` 299 KB of the SDK object, link map symbols) | `VersionFloor.o` 366 KB mapped: 299 KB text, 12 KB bss, 8 KB const, 8 KB eh_frame, 7 KB data, 6.7 KB data const, 11 KB Swift reflection sections | value witnesses and outlined copies 94 KB (`VersionFloor.State` 10.7, `CacheRecord` 10.2, `ForceUpdateScreen` 8.8, `SoftUpdateCard` 8.6, `Decided` 7.8, `Decision` 7.8, `ParsedResponse` 6.9, `VersionFloorView` 5.8, `FetchResult` 5.7 KB), UI types 76 KB in total, Codable 26 KB, JSON and dictionary specializations 12 KB, `StateMachine` 32 KB, executable `LINKEDIT` 98 KB (32 KB chained fixups) | n/a | after the pass the witnesses are 31 KB (`Decision` 7.6 of them) |
| Size | Why linked but unused costs the same | `-Xlinker -why_live` on `ResponseParser.parse` in an app that never imports the SDK; the same app with the package linked and unused | 513,168 bytes unused against 513,176 used; Xcode merges a package into one `VersionFloor.o` (`clang -r`), so the whole object is always linked, and `-dead_strip` removed 1.3 KB because every type descriptor in the Swift metadata sections is a live root (chain: parse, `fetch`, `resolve`, `check`, class metadata, type descriptor) | n/a | by design of Swift metadata, not fixable inside the SDK |
| Size | iOS core without UI (what a separate UI product would save) | the package minus `UI/` and `Presentation.swift` (opener kept), app calls `configure` only | 292,448 bytes: +219,696 over the baseline (215 KB), so the UI layer costs 155 KB | under 300 KB | would be met; needs a product split, a public surface change that needs owner approval, not done |
| Size | React Native | `node react-native/scripts/check-size.mjs` | 24,773 bytes minified | under 30,720 | met |
| Size | Flutter | `dart run tool/check_package.dart` | ok, Dart only, no native code | Dart only | met |
| Network | all | stub request counter after a fresh install and 5 s settle | 1 request per first launch on Android native and Flutter Android; iOS native, Flutter, React Native and Expo 1 request over 10 launches (fresh cache hit after the first). Android React Native and Expo release builds block cleartext HTTP to the stub, so their count is 0 there and not measured | one per check | met where measurable |
| Response size | local decision Worker, port 8788, DB `versionfloor_demo`, key `vf_pub_DevSeedProductionKey0001`, read only | `curl` of the seeded rules for ios and android at several versions | largest body 499 bytes (android force update); ios 480; ok 186 | under 2 KB | met (the seed has only force update rules, no maintenance or soft update body) |
| Dependencies | iOS | `sdks/Package.swift` | no `dependencies:` entry | none | met |
| Dependencies | Android | `:versionfloor:dependencies --configuration releaseRuntimeClasspath` | direct: `kotlinx-coroutines-core` (api) and `androidx.lifecycle:lifecycle-process`; the rest is their transitive closure (`kotlin-stdlib`, `androidx.annotation`, `lifecycle-*`, `startup-runtime`, `profileinstaller`, `tracing`, `guava:listenablefuture`, `jspecify`, `jetbrains:annotations`) | list of 06 section 7.4 | met |

Notes: the Flutter Android run showed 10 requests in 10 launches because the harness force-stopped the app about 1 s after launch, before the cache write finished; with a 5 s wait the first launch made 1 request and the next two made 0. Timing code was temporary (not in SDK sources) and was reverted from the five example apps.

## Flutter notes

- `os_version`: the SDK sends the first 32 characters of the trimmed `Platform.operatingSystemVersion`, read behind an injectable reader. Confirmed on 2026-11-29 from the example app of TASK-060, read from the request query received by a local capture server:
  - iOS (simulator, iOS 26.0): `NSProcessInfo operatingSystemVersionString`, sent as `os_version=Version 26.0 (Build 23A343)` (27 characters).
  - Android (emulator, API 35 `google_apis_playstore` arm64): the system property `ro.build.display.id`, sent as `os_version=AP31.240517.022`, the same value as `adb shell getprop ro.build.display.id`; `ro.build.version.release` on that image is `15`, which is not what is sent. The runtime returns null when the property is empty, which the SDK treats as omitted.
- Response size rule: a body over 65,536 bytes is invalid (06 section 4, D-93).
- Runtime dependencies use caret ranges, as a library must: `shared_preferences` `^2.5.4` keeps the Flutter 3.38 floor (2.5.6 needs Flutter 3.41).
- Size: the package is Dart only (`tool/check_package.dart` enforces it); the publish dry run reports a 37 KB compressed archive.
- Back handling: the scope sits above the `Navigator`, where `PopScope` has no route to register with. It consumes Android back through a `WidgetsBindingObserver`, tells the platform it handles back with `NavigationNotification`, and registers a `PopEntry` with `canPop` false on the top route of every host Navigator, so back pops no host route under a screen (tests in `test/ui/version_floor_scope_test.dart`). Checked on the API 35 emulator: back leaves the force update screen in the foreground.
- Foreground trigger: `VersionFloor` itself listens for resume (an `AppLifecycleListener` registered in a microtask after `configure`, so headless apps get it too); the scope only pauses the maintenance timer while the app is hidden or paused. Under a blocking screen the host is wrapped in `ExcludeFocus`, so keyboard input no longer reaches it.
- `cacheTtl`, `firstResolved`, `holdUntilFirstDecision` and `ensureResumeListener()` are scope-only members in an unexported extension (`VersionFloorInternals`), not public API.
- Default screens (TASK-094, D-83): force update, maintenance and soft update share one card over a dim `ModalBarrier` scrim (not dismissible), the app visible behind and inert; texts scroll inside the card, which stays inside the safe area. Tests: scrim tap on both blocking states and card bounds at text scale 2.0.

## iOS notes

- `os_version` is `ProcessInfo.operatingSystemVersion` as `major.minor`, plus `.patch` when it is not 0 (for example `17.4`, `17.4.1`), read behind an injectable reader; the same text as `UIDevice.current.systemVersion`.
- Foreground trigger (p4 gate fix A4-1): `VersionFloor.configure` itself observes `UIApplication.willEnterForegroundNotification` and calls `check()` (TTL honored), so headless apps get it too. `VersionFloorView` and `VersionFloorPresenter` only pause maintenance polling while the scene is not active, so a UI layer adds no second check. Unit tests post a private notification through the injectable center.
- UIKit presenter accessibility (p4 gate fix I-4): while a screen is up the overlay window is modal for accessibility and the scene's other windows get `accessibilityElementsHidden`, restored on hide and detach. `accessibilityViewIsModal` alone left the host elements in the tree (measured with XCUITest on an iOS 26.0 simulator); the smoke case `testForceUpdateWithUIKitPresenter` now asserts they are gone. VoiceOver itself was not run. A window that becomes visible while a screen is up, or a host window shown after the presenter attached, is hidden too (`UIWindow.didBecomeVisibleNotification`, p4 gate round 3; hosted tests in `PresenterSceneTests`).
- SwiftUI `VersionFloorView` and host sheets (p4 gate round 3): no screen disables the host any more (no `.disabled`), so a sheet or cover the host has open stays operable and its exit works; the host takes no touches and is hidden from accessibility while a screen shows. The in-tree dialog is drawn under a host `.sheet` or `.fullScreenCover`, soft and blocking alike (measured in `HostSheetTests`); the dialog appears as soon as the host closes its modal (hosted tests `testHostModalCanBeClosedUnderABlockingScreen`, `testNoScreenDisablesAHostSheetOrCover`). Apps that need the block above their own modals use the UIKit presenter.
- `holdUntilFirstDecision` is honored by `VersionFloorView` and the `.versionFloor()` modifier (empty system background view for up to 2 seconds). `VersionFloorPresenter` ignores it: n/a, it sits on top of content it does not own (06 section 4).
- UI (TASK-066): SwiftUI `VersionFloorView` and `.versionFloor()`, UIKit `VersionFloorPresenter.attach(to:)` hosting the same views in an overlay window; custom builders return `AnyView`. Checked on an iOS 26.0 simulator against the stub server (force update in both modes, maintenance at the largest accessibility size, soft update). VoiceOver and right-to-left were hosted without crash in tests but not listened to or looked at on a device.
- Dialogs (TASK-094, D-83): all three default screens are one `VFDialog`, a centered card (max width 400, 24 pt margin) over a 54 percent black scrim that swallows taps; long text or the largest accessibility size scrolls inside the card, which is capped to the safe area. Checked on an iOS 26 simulator (force update and maintenance, default and `accessibility-extra-extra-extra-large`, app visible behind) and by XCUITest: a scrim tap leaves both blocking dialogs up and the host button unhittable, in modifier and presenter mode; a unit test hit-tests the scrim. Dark mode and VoiceOver were not looked at.
- While any screen shows, `VersionFloorView` keeps the host content out of touches (`allowsHitTesting`) and out of VoiceOver (`accessibilityHidden`) without `.disabled`. A blocking screen (force update, maintenance) also ends the host's text input first responder, in `VersionFloorView` and in `VersionFloorPresenter` (hosted tests `testBlockingScreenResignsHostFirstResponder`, `testBlockingScreenResignsAFieldInAHostSheet`; UI smoke `testBlockingScreenTakesFocusWith...`). A soft update leaves host focus alone. Not tried with a hardware keyboard or Full Keyboard Access.
- `swift test` needs macOS only because the manifest also declares `.macOS(.v12)`; macOS is not a supported consumer platform.
- Privacy and release (TASK-067): `PrivacyInfo.xcprivacy` ships as a package resource (no tracking, two declared collected data types, Other Diagnostic Data and Product Interaction, not linked and not used for tracking, zero required-reason API uses; see PRIVACY.md), `xcodebuild docbuild` succeeds with every public symbol documented (`ios/scripts/undocumented-symbols.sh`), `examples/ios/scripts/ci-tests.sh` runs the hosted tests and the XCUITest smoke on a throwaway simulator and is part of the iOS CI job, and `.github/workflows/release-ios.yml` creates a GitHub Release only when `SDK_PUBLISH_ENABLED` is `true`.

## React Native notes

- `os_version`: the SDK sends `Platform.Version` on iOS (a string, `constants.osVersion`) and `Platform.constants.Release` on Android (a string such as `14`; `Platform.Version` is the API level there). Both read in `react-native@0.77.3` sources on 2026-12-01 (`Platform.ios.js`, `Platform.android.js`); a value that is not a non-empty string is omitted. Not yet observed on a running device or simulator.
- Size (TASK-064): `scripts/check-size.mjs` bundles `src/index.ts` minified with esbuild 0.28.2 (react, react-native and the optional peers external) and printed 24,673 bytes against the 30,720 limit and exits 1 with the limit lowered to 20,000 (shown once, then restored). Current size in Budgets measured.
- Bare app proof (TASK-064): the default path was taken, `examples/react-native` (community CLI, React Native 0.77.3, `react-native-device-info` 15.0.2, AsyncStorage 2.2.0, config in `src/config.ts`). Both native projects build (Android `assembleDebug` and `assembleRelease`, iOS `xcodebuild` Debug for an iOS 26.0 simulator). Against the stub server the force update screen showed on the Android API 35 emulator and the iOS 26.0 simulator. The app has no Expo module, so version and build can only come from `react-native-device-info`: the stub logged `?platform=android&version=1.0&build=1&locale=en-US&os_version=15` and `?platform=ios&version=1.0&build=1&locale=en-TR&os_version=26.0`, equal to the native `versionName`/`versionCode` and the Xcode marketing version and build. The packed tarball (`pnpm pack`) was unpacked into a copy of the bare app outside the workspace: `tsc --noEmit` resolved the types from `lib/typescript` of the tarball and `react-native bundle` (Metro 0.81.5, iOS) succeeded.
- Optional peers: Metro drops an unresolved optional dependency from a module's dependency map and shifts the index of later requires in the same file, so the SDK keeps one optional `require` per file (`src/adapters/load*.ts`), run when that file loads. A `require` of a missing module made later, outside the module load that Metro guards, was reported as a fatal error: the first bare iOS run covered the screen with a red box. With the require at file load the red box is gone on iOS; in a bare dev build each missing Expo module (`expo-application`, `expo-localization`) still logs "Requiring unknown module undefined" (LogBox badge on Android), which the SDK catches. The Android release build (`assembleRelease`, Hermes) without those modules started, logged no fatal error and showed the screen. The dev-only log is not avoidable from the SDK: Metro raises it for any unresolved optional require.
- Maestro smoke (TASK-064): `examples/expo/scripts/smoke.sh android` and `smoke.sh ios` passed on an own API 35 emulator and an iOS 26.0 simulator (development build, `force_update` then `ok`), and left no stub or Metro process. The script requires `ANDROID_SERIAL` or `SIM_UDID`. The foreground check follows the cache TTL (300 s), so the script starts the stub with `--ttl 2`. On iOS the flow closes the dev menu that the development client shows on first launch.
- The provider, hook and screens use React Native core components only. All three screens are a centered card (max width 400, scrolls inside, never taller than the safe area) over a dim scrim in a transparent `Modal` (D-83, TASK-094); the app stays visible behind. Blocking dialogs have no close control, `onRequestClose` and a scrim tap do nothing; the soft dialog maps back to `dismissSoftUpdate()`. A custom render prop replaces the whole presentation: its output is drawn directly in the transparent non-dismissible `Modal`, with no scrim and no card, and the same back handling (ignored on the blocking screens, a dismissal on the soft one) and `accessibilityViewIsModal` still apply. On Android the default card keeps a 48 dp bottom inset (48 dp at the sides in landscape) for a 3-button navigation bar; that the card overlapped the bar before the inset is inferred from the RN sources, not run on an emulator. `firstResolved`, `holdUntilFirstDecision` and `cacheTtlSeconds` are provider wiring on the internal object, not public API.
- The foreground trigger lives in the core (`AppState` listener added by `configure`), so it also runs without the provider; the provider only pauses maintenance polling while the app is in the `background` state.
- Device checks (Expo Go 54, Android API 35 emulator and iOS 26.0 simulator, 2026-12-02): the force update, maintenance and soft update screens render on both; on Android back leaves the blocking screens up and a font scale of 2.0 keeps them readable (this backs `Dynamic text size`, checked on Android only).
- Default screens: confirmed visually on both platforms in light mode only. Dark mode, a development build, tablets and landscape were not tried.
- Dialog layout (TASK-094): `examples/expo` development build on an own API 35 emulator and iOS 26.0 simulator, force update and maintenance at default and the largest font scale (Android 2.0, iOS accessibility XXXL): card over the dimmed app, no clipping, content scrolls. Jest asserts the transparent `Modal`, the app still mounted behind and that a scrim press and a back request leave both blocking states up; the Maestro smoke taps the scrim (and presses back on Android) in both states. The iOS scrim keeps the card inside the safe area with a fixed 64 pt inset (top and bottom in portrait, sides in landscape) instead of the deprecated core `SafeAreaView`, so there is no warning and no dependency; Android adds none. The inset is a rounded-up constant, not read from the device. At XXXL a long word such as "required" breaks across lines.
- Screen reader labels: roles and labels are asserted in Jest tests (including the soft dialog label); the screens were not read with VoiceOver or TalkBack.
- Right-to-left layout (TASK-072, 2026-12-02): bare example on an API 35 emulator (app locale ar-EG, home page right-aligned, buttons order flipped) and an iOS 26.0 simulator (Arabic locale): the soft update dialog stays centred with stacked buttons and no clipping. Expo development build and Expo Go checked on the iOS simulator; on Android only the development build, without a separate RTL confirmation.
- `useVersionFloor()` has no provider requirement: outside one it returns the `ok` fallback decision.
- HTTP cache bypass: the SDK sends no cache header and relies on the server's `Cache-Control: no-store` (04 section 5.1); `fetch` has no cache switch: for `cache: 'no-store'` its polyfill (`whatwg-fetch` 3.6.20) appends `_=<timestamp>` to the URL, a query parameter the decision API contract does not declare, and 06 allows no other header. The server's `Cache-Control: no-store` covers it (Android OkHttp and the iOS `NSURLSession` cache do not store a `no-store` response; library rules, not checked on a device). Covered by the contract (10 section 5.1).
- `requestTimeout` is in milliseconds (JavaScript convention); `reset()` and `dismissSoftUpdate()` resolve to `undefined`.

## Android notes

- `os_version` is `Build.VERSION.RELEASE` (for example `14`) behind an injectable reader, trimmed, cut to 32 characters and omitted when empty.
- `openStore()` and `openMaintenanceLink()` check the scheme allowlist and call the real opener (TASK-069): a Play URL (`https://play.google.com/store/apps/details?id=...`) tries `market://details?id=...` first and falls back to the `https` URL when no handler exists; other URLs open as given. The intent starts from the application context with `FLAG_ACTIVITY_NEW_TASK`.
- The decision request carries `Pragma: no-cache` and `Cache-Control: no-cache`, added by `HttpURLConnection` for `useCaches = false`; `X-VersionFloor-SDK` is the only header the SDK sets.
- `apiCheck` uses the binary-compatibility-validator plugin, which does not see AGP 9 built-in Kotlin yet, so `android.builtInKotlin=false` and `android.newDsl=false` are set in `gradle.properties` (both are removed in AGP 10).
- Loopback client tests use a small `ServerSocket` server: the JDK `HttpServer` is not visible to Android unit-test compilation.
- Default UI (TASK-069): `VersionFloorPresenter.attach(application, ui)` shows non-cancelable dialogs on the resumed activity (all three are a centered card over the dimmed app since TASK-094 and D-83; force update and maintenance are not cancelable and ignore back and outside taps, a custom view factory for them still replaces the whole presentation full screen). A dialog is dismissed when its activity pauses and shown again on the next resumed activity, so recreation re-shows it. Back on the soft dialog acts as the secondary button; an outside tap does nothing (test `outsideTapOnTheSoftDialogKeepsItShowingAndRecordsNothing`). `attach` called off the main thread is posted to it and never throws. The screens are built from platform views only (no string or other resources, `resourcePrefix` is `vf_`).
- Foreground trigger: `VersionFloor.configure` itself observes `ProcessLifecycleOwner` `ON_START` (registered on the main thread, the replayed initial event is ignored) and calls `check()`, with or without the presenter or the Compose gate, and whatever `autoCheck` says; neither UI module checks on foreground any more (test `aHeadlessAppChecksOnEveryForegroundTransition`). Maintenance polling runs in a coroutine on the main thread while the maintenance screen is visible, every `cache.ttl_seconds` of the last response. One request attempt is capped at `requestTimeoutMillis` including DNS (the caller stops waiting at the deadline).
- Compose gate while a screen shows: the host content takes no focus (a focus group with `canFocus = false` and a cancelled `enter`, so lazy lists and a screen present at the first frame are covered; test `tabAndEnterNeverReachLazyHostItemsWhenTheScreenIsThereFromTheFirstFrame`), the focus and the IME are cleared and focus moves into the dialog, which keeps Tab inside it; the gate's `BackHandler` is composed after the content and re-added when a screen appears, so it wins over host `BackHandler`s registered before it (a handler a host adds while the screen is already visible would still win; not covered). Scrim and card swallow taps with `detectTapGestures` (no click semantics, no focus target) and do not consume drags, so a tall card scrolls at large font scale (test `aTallCardScrollsByDragAtLargeFontScaleAndItsPrimaryButtonIsReachable`). Tests in `GateTest`.
- `holdUntilFirstDecision` is honored by the Compose gate `VersionFloor { }` only (empty box in the host background color, released at the first resolution, at a non-ok decision or after 2 seconds). It has no effect on the View presenter; that is recorded as n/a in the row above.
- `:versionfloor-compose` has no Material dependency: the default screens use `foundation` and read colors from the host activity theme (`colorBackground`, `textColorPrimary`, `colorPrimary` then `colorAccent`), like the View screens. The gate marks its activity as a host through `@VersionFloorInternalApi` members of `VersionFloorPresenter`, so the presenter skips it. Those members, `VersionFloor.firstResolved`, `cacheTtlSeconds()`, `holdUntilFirstDecision()` and `report()` are the extra surface the Compose module needs; they are not part of the cross-SDK surface.
- `lifecycle` is pinned to 2.9.4 (was 2.11.1): `lifecycle-runtime-compose` 2.11.x needs `compileSdk` 37, which would force every app that uses the Compose module to compile against 37. Compose is pinned to 1.10.6 and activity-compose to 1.12.4 for the same reason; with them the Compose module needs `compileSdk` 36 (activity-compose 1.12.4), which is what the apps that use it must compile against. `ObsoleteLintCustomCheck` is disabled because the lifecycle 2.9.4 lint jar targets an older Kotlin analysis API.
- Publishing and release checks (TASK-070): `com.vanniktech.maven.publish` 0.37.0 (Central Portal, signing only when `signingInMemoryKey` is set) and Dokka 2.3.0 on both modules; `publishToMavenLocal` writes `.aar`, `.pom`, `.module`, sources and javadoc jars per artifact. The core POM lists `kotlinx-coroutines-core` (compile), `kotlin-stdlib` (compile) and `lifecycle-process` (runtime). Dokka fails on an undocumented public declaration and is part of `check`. `checkAarSize` is part of `check`: the release AAR of `:versionfloor` measured 149,984 bytes on 2026-12-02 (limit 153,600, unminified), so the size row is done.
- Instrumented smoke: `examples/android/scripts/smoke.sh` runs 2 UiAutomator cases (force update on the View activity and on the Compose activity, back keeps the screen, switching the stub to `ok` and returning to the foreground shows the home content) in debug and with `--minified` (R8 build type `smokeRelease`). The app is forced to fetch on every activity start in these runs (`-PvgForceCheckOnStart=true`): the foreground check follows the cache TTL (300 s for the force update fixture), so without it the switched fixture would not show for five minutes. No `consumer-rules.pro` was needed.
- Forced check joining a normal check: fixed in TASK-072 in all four SDKs, see "Audit TASK-072" below.
- Not checked on a device or emulator in this task (instrumented smoke is TASK-070): the example app was only built (`assembleDebug`).

## Audit TASK-072

Date 2026-12-02, base commit `b29fe2c` plus the uncommitted TASK-072 working tree (the commit hash is added by the orchestrator when the task is committed).

### Scenario and fixture counts

`sdks/contract/scenarios/` holds 55 files; `sdks/contract/fixtures/responses/` holds 22 response fixtures plus `manifest.json`, which lists exactly those 22 (each SDK test asserts the manifest equals the directory). Counts come from the per-case results of one local run of the four suites (Flutter JSON reporter, Jest JSON, `swift test` case lines, Android JUnit XML).

| SDK | Scenario files executed | Fixture files parsed | Suite result |
| --- | --- | --- | --- |
| Flutter | 55 of 55 | 22 of 22 | 194 tests passed |
| React Native | 55 of 55 | 22 of 22 | 188 tests passed |
| iOS | 55 of 55 | 22 of 22 | 70 tests in 9 suites passed on the host, 76 on a simulator |
| Android | 55 of 55 | 22 of 22 (one test iterates the manifest) | 140 tests passed (core module, debug) |

### Public names

Capabilities of 06 section 3, checked against `flutter/lib/versionfloor.dart`, `react-native/src/index.ts`, the `Package.swift` sources and the `apiCheck` dumps (`android/*/api/*.api`).

| Capability | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| configure | `VersionFloor.configure(appKey, options: VfOptions)` | `VersionFloor.configure(appKey, options?)` | `VersionFloor.configure(appKey:options:)` | `VersionFloor.configure(context, appKey, options)` (the extra `Context` is the platform's way) |
| Options type | `VfOptions` | `Options` | `VersionFloorOptions` | `VersionFloorOptions` and `.Builder` |
| baseUrl, appVersion, buildNumber, locale | same names | same names | `baseURL`, `appVersion`, `buildNumber`, `locale` | same names |
| requestTimeout | `requestTimeout` (`Duration`) | `requestTimeout` (milliseconds) | `requestTimeout` (seconds) | `requestTimeoutMillis` |
| autoCheck, enabled, holdUntilFirstDecision | same names | same names | same names | same names |
| logLevel, onError | `VfLogLevel`, `VfErrorHandler` | `LogLevel`, `(error) => void` | `VersionFloorLogLevel`, `onError` | `LogLevel`, `ErrorHandler` |
| check(force) | `check({force})` | `check({force})` | `check(force:)` | `check(force)` suspend, plus callback overloads |
| Current decision | `decision.value` | `getDecision()` | `decision` | `decision.value` |
| Change stream | `decision` (`ValueListenable`) | `subscribe(listener)`, `useVersionFloor()` | `decisions` (`AsyncStream`) | `decision` (`StateFlow`), `addDecisionListener` |
| Actions | `openStore`, `dismissSoftUpdate`, `openMaintenanceLink`, `reset` | same names | same names | same names |
| Gate | `VersionFloorScope` | `VersionFloorProvider` | `VersionFloorView`, `.versionFloor()`, `VersionFloorPresenter.attach(to:)` | `VersionFloorPresenter.attach(application, ui)`, Compose `VersionFloor { }` |
| Theming | `VfTheme` | `VfTheme` | `VersionFloorTheme` | `VersionFloorTheme` |
| Per-state builders | `forceUpdateBuilder`, `softUpdateBuilder`, `maintenanceBuilder` | `renderForceUpdate`, `renderSoftUpdate`, `renderMaintenance` | `forceUpdate`, `softUpdate`, `maintenance` | `VersionFloorUi.Builder.forceUpdate/softUpdate/maintenance`, Compose parameters of the same names |
| Decision fields | `status`, `source`, `shouldPrompt`, `update`, `maintenance`, `revision`, `ruleId`, `fetchedAt` (`VfDecision`) | same names (`Decision`) | same names (`Decision`) | same names (`Decision`) |

Deviations from 06 section 7: none found; the per-platform spellings above are the language conventions section 3 allows. `reset()` on React Native resolves to `undefined` and `requestTimeout` is in milliseconds there (already noted below).

### Behaviors the scenarios do not cover

| Behavior | Result |
| --- | --- |
| `reset()` clears record and dismissals, sets `ok`/`fallback`, sends no request | Same in all four. Unit tests: Flutter `reset deletes the record, restores fallback and starts no request`, React Native `reset deletes the record, sets ok, starts no request, and the next check fetches`, iOS `resetDeletesTheRecordAndStartsNoRequest`, Android `resetDeletesTheRecordAndTheNextCheckFetches` |
| Initial decision | `ok` with source `fallback` before the first resolution in all four (`Decision.FALLBACK`, `VfDecision.fallback`, `FALLBACK_DECISION`, `Decision.fallback`) |
| `holdUntilFirstDecision` | Default false in all four; 2 second cap in the four wrapping gates (`_holdCap`, `HOLD_CAP_MS` in the provider, `holdCap`, Compose `HOLD_CAP_MS`); no effect on the UIKit and Android View presenters (`hold: false` for the presenter) |
| Single retry after 500 ms | `_retryDelay`, `RETRY_DELAY_MS`, `retryDelayNs` and `RETRY_DELAY_MS` in the four clients; 4xx and 429 are not retried (`status < 500`) |
| Second `configure` | Ignored and logged at warning in all four |
| Scheme allowlist on both open actions | Same allowlist and tests in all four (`https`, `itms-apps`, `market`) |
| `X-VersionFloor-SDK` | `flutter/0.1.0`, `react-native/0.1.0`, `ios/0.1.0`, `android/0.1.0`, equal to each package version |
| Back press on the soft dialog | Records a dismissal in Flutter, React Native, Android View and Compose; iOS has no back press (n/a) |
| Tap on the scrim of the soft dialog | Differed: Android (View and Compose) dismissed and recorded a dismissal, the other three swallowed the tap. Fixed in TASK-072: it does nothing on all four, like the blocking dialogs (D-83). Android Compose test `softUpdateScrimTapDoesNothing` |
| Forced check joining a normal check | Differed from the intent of `force`: all four returned the running check's result even when it was answered from cache with no request, so a forced call could return the old cached decision (the Android and iOS example workarounds). Fixed in TASK-072 in all four state machines: a forced call that joins a non-forced running check waits for it and, when its source is `cache`, runs its own forced check; when the running check already fetched (or failed to), it joins, so a burst still makes one request. No contract change: 06 says concurrent calls share one request and the scenarios are sequential. Tests: Flutter `a forced check joining a check answered from cache still fetches`, React Native `runs a forced check that joined a check answered from cache`, iOS `forcedCheckJoiningACacheAnsweredCheckStillFetches`, Android `aForcedCheckJoiningACacheAnsweredCheckStillFetches` |
| `os_version` | Sent on every check by all four, at most 32 characters, not in the cache request key, no option overrides it (see the strings below) |

### `os_version` strings sent

Read from the `query:` lines of `tools/stub-server.mjs --print-headers`. The iOS and Android rows were captured in TASK-072 on 2026-12-02 by the example smokes (`examples/ios/scripts/ui-smoke.sh` on a throwaway iOS 26.0 simulator, `examples/android/scripts/smoke.sh` on an own API 35 `google_apis_playstore` arm64 emulator, both deleted afterwards; the scripts now also print the query lines). The Flutter and React Native rows were captured in TASK-060 (2026-11-29) and TASK-064 (2026-12-02).

| SDK | Android emulator (API 35, Android 15) | iOS simulator (iOS 26.0) |
| --- | --- | --- |
| Flutter | `AP31.240517.022` (raw `Platform.operatingSystemVersion`, as 06 fixes it) | `Version 26.0 (Build 23A343)` |
| React Native | `15` | `26.0` |
| iOS | not applicable | `26.0` |
| Android | `15` | not applicable |

The `User-Agent` values in `PRIVACY.md` for iOS and Android were seen again in the same runs and are unchanged.

### Version alignment and privacy

All four packages are at `0.1.0` (`pubspec.yaml`, `package.json`, `VERSION_NAME` in `android/gradle.properties`, the iOS `sdkVersion` constant) and each header value carries that version. `PRIVACY.md` has four complete rows and both store sections, no `todo` cell, and each README links it.

### Open gaps

None touching 06 section 3, section 4 or a scenario.

- HTTP cache on React Native: `fetch` with `cache: 'no-store'` appends `_=<timestamp>` (an undeclared query parameter) and a `Cache-Control` request header would break the rule that `X-VersionFloor-SDK` is the only custom header. The bypass relies on the server's `Cache-Control: no-store` (04 section 5.1), which the decision API always sends. Covered by the contract, not a gap.
- Host modals (documented, D-86): a blocking dialog of the SwiftUI view, the Compose gate and React Native on iOS renders under a modal the host already shows and appears when it closes. The iOS UIKit presenter, the Android View presenter and Flutter show it on top; React Native on Android is inferred on top, not run. No SDK change; see 06 section 5 and `docs/plan/review/p4-host-modal-layering.md`.
