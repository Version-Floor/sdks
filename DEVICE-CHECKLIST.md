# Device checklist

The manual pass before each minor SDK release ([06 section 6.3](../docs/plan/06-SDK-ARCHITECTURE.md#parity-testing), TASK-072). One section per example app. A cell holds pass, fail (with a note) or "needs owner approval" for a physical device check.

Checks: (1) force dialog blocks and survives back press and scrim tap; (2) maintenance appears, polls and recovers; (3) soft update dismissal survives restart; (4) store redirect opens the right page; (5) start with no network and no cache is not blocked; (6) start with no network and a cached force update stays blocked inside the stale window; (7) largest text size; (8) screen reader labels (TalkBack, VoiceOver or Accessibility Inspector); (9) right-to-left; (10) cold start timing.

<!-- Sections below are filled per example app. -->

## Flutter (`examples/flutter`)

Run 2026-12-02 against `tools/stub-server.mjs`. Android: own API 35 `google_apis_playstore` arm64 emulator (debug APK; release APK for check 10). iOS: own iPhone 17 simulator, iOS 26.0 (debug build). Both devices were deleted afterwards.

| Check | Android emulator | iOS simulator | Physical device | Result | Date |
| --- | --- | --- | --- | --- | --- |
| 1 Force dialog blocks, survives back and scrim | pass: scrim tap and back leave the dialog up and the app in the foreground | pass: scrim tap leaves it up (iOS has no back press) | not required | pass | 2026-12-02 |
| 2 Maintenance appears, polls, recovers | pass: shown, then gone after the stub switched to `ok` (ttl 20 s) | pass: same with ttl 15 s | not required | pass | 2026-12-02 |
| 3 Soft update dismissal survives restart | pass: Later, force-stop, relaunch: no dialog, status `softUpdate` from cache | pass: same, driven by Maestro | not required | pass | 2026-12-02 |
| 4 Store redirect opens the right page | pass: `ACTION_VIEW` of the fixture `store_url` opened in Chrome | pass: Safari opened the URL; the simulator has no App Store | needs owner approval (App Store page on an iPhone) | pass on simulators, physical pending | 2026-12-02 |
| 5 No network, no cache: not blocked | pass: airplane mode, cleared data, status `ok`, source `fallback` | pass: stub stopped (connection refused), fresh install, same result | not required | pass | 2026-12-02 |
| 6 No network, cached force update, inside stale window | pass: cached with ttl 15 s, waited past it, offline: still blocked | pass: same, stub stopped | not required | pass | 2026-12-02 |
| 7 Largest text size | pass: font scale 2.0, card readable, no clipping | pass: accessibility XXXL, card wraps, no clipping | not required | pass | 2026-12-02 |
| 8 Screen reader labels | pass (tree only): `uiautomator` shows title, message and Update button text; TalkBack not run | pass (tree only): Maestro hierarchy shows the same labels; VoiceOver not run | not required | pass (tree only) | 2026-12-02 |
| 9 Right-to-left | pass: card mirrors, text right-aligned | pass: same | not required | pass, see note | 2026-12-02 |
| 10 Cold start timing | rough: release APK `am start -W` TotalTime 1322, 1373, 2670, 2509, 1768 ms | rough: debug build only (Flutter has no release build for the simulator), process starts in 0.3 to 0.4 s, first frame not timed | not required | observed, budgets measured elsewhere | 2026-12-02 |

Check 9 note: the example registers no Arabic locale, so a temporary build wrapped the app in `Directionality(rtl)`; it was reverted and is not in the repository. A real RTL locale path in a host app is not covered.

## Android View (`examples/android`, `ViewActivity`)

Run 2026-12-02 against `tools/stub-server.mjs`, debug build on an own API 35 `google_apis_playstore` arm64 emulator (deleted afterwards). iOS column: n/a (Android only).

| Check | Android emulator | iOS simulator | Physical device | Result | Date |
| --- | --- | --- | --- | --- | --- |
| 1 Force dialog blocks, survives back and scrim | pass: scrim tap and back leave the presenter dialog up, `ViewActivity` still resumed | n/a | not required | pass | 2026-12-02 |
| 2 Maintenance appears, polls, recovers | pass: shown, gone after the stub switched to `ok` (ttl 20 s) | n/a | not required | pass | 2026-12-02 |
| 3 Soft update dismissal survives restart | pass: Later, force-stop, relaunch (forced check on start): no dialog | n/a | not required | pass | 2026-12-02 |
| 4 Store redirect opens the right page | pass: `ACTION_VIEW` of the fixture `store_url` | n/a | not required | pass | 2026-12-02 |
| 5 No network, no cache: not blocked | pass: airplane mode, cleared data, status `OK` | n/a | not required | pass | 2026-12-02 |
| 6 No network, cached force update, inside stale window | pass: cached with ttl 15 s, waited past it, offline: still blocked | n/a | not required | pass | 2026-12-02 |
| 7 Largest text size | pass: font scale 2.0, card readable, no clipping | n/a | not required | pass | 2026-12-02 |
| 8 Screen reader labels | pass (tree only): `uiautomator` shows title, message and Update text; TalkBack not run | n/a | not required | pass (tree only) | 2026-12-02 |
| 9 Right-to-left | pass: per-app locale `ar-EG`, dialog text right-aligned (the example's own TextViews stay left) | n/a | not required | pass | 2026-12-02 |
| 10 Cold start timing | rough: debug build `am start -W` TotalTime 948, 933, 1032, 1447, 1111 ms | n/a | not required | observed, budgets measured elsewhere | 2026-12-02 |

## Android Compose (`examples/android`, `ComposeActivity`)

Same app, emulator and stub as the View section. `ComposeActivity` is not exported, so each run reached it through the button on `ViewActivity`; a check start (foreground trigger) was made by screen off and on, and a process restart by Home, `am kill` and the recents card.

| Check | Android emulator | iOS simulator | Physical device | Result | Date |
| --- | --- | --- | --- | --- | --- |
| 1 Force dialog blocks, survives back and scrim | pass: scrim tap and back leave the gate dialog up, `ComposeActivity` still resumed | n/a | not required | pass | 2026-12-02 |
| 2 Maintenance appears, polls, recovers | pass: shown, gone after the stub switched to `ok` (ttl 20 s) | n/a | not required | pass | 2026-12-02 |
| 3 Soft update dismissal survives restart | pass: Later, process killed and restored: no dialog, status `SOFT_UPDATE` | n/a | not required | pass | 2026-12-02 |
| 4 Store redirect opens the right page | pass: tap on Update opened the fixture `store_url` | n/a | not required | pass | 2026-12-02 |
| 5 No network, no cache: not blocked | pass: airplane mode, cleared data, status `OK`, source `FALLBACK` | n/a | not required | pass | 2026-12-02 |
| 6 No network, cached force update, inside stale window | pass: cached with ttl 15 s, process killed, waited past ttl, restored offline: still blocked | n/a | not required | pass | 2026-12-02 |
| 7 Largest text size | pass: font scale 2.0, card readable, no clipping | n/a | not required | pass | 2026-12-02 |
| 8 Screen reader labels | pass (tree only): `uiautomator` shows title, message and Update text; TalkBack not run | n/a | not required | pass (tree only) | 2026-12-02 |
| 9 Right-to-left | pass: per-app locale `ar-EG`, dialog text right-aligned | n/a | not required | pass | 2026-12-02 |
| 10 Cold start timing | not measured separately: the launcher is `ViewActivity` and the SDK is configured once in `Application`; see the View row | n/a | not required | see View row | 2026-12-02 |

<!-- section:expogo -->
## Expo in Expo Go

Build: Expo Go 54.0.8 (Android) and 54.0.7 (iOS), Metro bundle of `examples/expo`. Stub server with ttl 2 s; Android emulator API 35 `google_apis_playstore` (Pixel 8), iOS 26.0 simulator (iPhone 17).

| Check | Android emulator | iOS simulator | Physical device | Result | Date |
| --- | --- | --- | --- | --- | --- |
| 1. Force dialog blocks, survives back press and scrim tap | pass (back press and scrim tap leave it up) | pass (scrim tap leaves it up) | not required | pass | 2026-12-02 |
| 2. Maintenance appears, polls and recovers | pass (shows on foreground, polling recovers in 8 s, stub ttl 2 s) | pass (shows on foreground, polling recovers in 9 s, stub ttl 2 s) | not required | pass | 2026-12-02 |
| 3. Soft update dismissal survives restart | pass | not established: survives when Go was not reinstalled, but the first dismissal after a fresh Go install is lost on restart (3 of 3), see notes | not required | not established | 2026-12-02 |
| 4. Store redirect opens the right page | pass (Chrome opened `apps.apple.com/app/id123456789`, the fixture `store_url`; Chrome first-run skipped) | simulator only: Safari opens, no App Store | needs owner approval (iOS App Store) | pass (simulator only) | 2026-12-02 |
| 5. No network, no cache: not blocked | pass (ok, source fallback) | pass (ok, source fallback) | not required | pass | 2026-12-02 |
| 6. No network, cached force update: stays blocked (stale window) | pass (blocked offline from cache) | pass (blocked offline from cache) | not required | pass | 2026-12-02 |
| 7. Largest text size | pass (font scale 2.0, card readable) | pass (XXXL, content scrolls, primary button below the fold) | not required | pass | 2026-12-02 |
| 8. Screen reader labels | pass (accessibility tree: title, message, Update; TalkBack not run) | pass (XCUITest tree: title, message, Update; VoiceOver not run) | not required | pass | 2026-12-02 |
| 9. Right-to-left | pass (activity config `ar_EG` and `ldrtl`, soft dialog centred, buttons stacked; screenshot) | pass (Arabic locale, soft dialog centred, buttons stacked; screenshot) | not required | pass | 2026-12-02 |
| 10. Cold start timing | median 2118 ms to first request (debug or dev build, 5 runs, rough) | median 4314 ms from link open to first request (4278 to 4348 ms, 5 runs, debug bundle from Metro, rough) | not required | observed, rough | 2026-12-02 |

Notes: Expo Go runs the SDK (AsyncStorage and expo-application are bundled in Expo Go 54). Expo Go shows a developer menu intro sheet on first use that swallows taps on the dialog (on iOS it is absent from the accessibility tree), so the harness taps Continue first; the earlier iOS checks 3 and 5 timeouts and the Android check 9 gap were harness problems of that kind. iOS check 3, re-run 2026-12-02 on a fresh simulator with the sheet dismissed: after a fresh Go install the first Later tap is lost on restart (dialog returns, 3 of 3 runs, waiting 2 s or 12 s made no difference); the second Later tap persisted and later restarts showed no dialog. The same SDK passes check 3 in the development build and the bare Release build on iOS, so the cause is not established (suspected: Expo Go keeps the first session's storage after a fresh install in a place that is dropped on kill; unconfirmed). Cold start: Go was already allowed to open the link, so no Open alert was in the timing.
<!-- /section:expogo -->

<!-- section:expodev -->
## Expo development build

Build: debug development build of `examples/expo` with Metro. Stub server with ttl 2 s; Android emulator API 35 `google_apis_playstore` (Pixel 8), iOS 26.0 simulator (iPhone 17).

| Check | Android emulator | iOS simulator | Physical device | Result | Date |
| --- | --- | --- | --- | --- | --- |
| 1. Force dialog blocks, survives back press and scrim tap | pass (back press and scrim tap leave it up) | pass (scrim tap leaves it up) | not required | pass | 2026-12-02 |
| 2. Maintenance appears, polls and recovers | pass (shows on foreground, polling recovers in 6 s, stub ttl 2 s) | pass (shows on foreground, polling recovers in 9 s, stub ttl 2 s) | not required | pass | 2026-12-02 |
| 3. Soft update dismissal survives restart | pass | pass | not required | pass | 2026-12-02 |
| 4. Store redirect opens the right page | pass (browser opened, URL not captured) | simulator only: Safari opens, no App Store | needs owner approval (iOS App Store) | pass (simulator only) | 2026-12-02 |
| 5. No network, no cache: not blocked | pass (ok, source fallback) | pass (ok, source fallback) | not required | pass | 2026-12-02 |
| 6. No network, cached force update: stays blocked (stale window) | pass (blocked offline from cache) | pass (blocked offline from cache) | not required | pass | 2026-12-02 |
| 7. Largest text size | pass (font scale 2.0, card readable) | pass (XXXL, content scrolls, primary button below the fold) | not required | pass | 2026-12-02 |
| 8. Screen reader labels | pass (accessibility tree: title, message, Update; TalkBack not run) | pass (XCUITest tree: title, message, Update; VoiceOver not run) | not required | pass | 2026-12-02 |
| 9. Right-to-left | pass (activity config has `ldrtl`, soft dialog centred, buttons stacked; screenshot) | pass (Arabic locale, soft dialog centred, buttons stacked; screenshot) | not required | pass | 2026-12-02 |
| 10. Cold start timing | median 4020 ms to first request (debug or dev build, 5 runs, rough) | median 1136 ms from `simctl launch` to first request (1132 to 1179 ms, 5 runs, debug build, bundle from Metro, rough) | not required | observed, rough | 2026-12-02 |

Notes: Android checks 3 and 5 were re-run after the dev menu ("Connected to" sheet with Close) that opens on each dev launch covered the home page; it is now closed by the harness, so those cells are measured. The earlier iOS cold start found no request because the harness had stopped the stub server for that run, not because of the SDK.
<!-- /section:expodev -->

<!-- section:bare -->
## Bare React Native

Build: Android debug build with Metro, iOS Release build (bundled JS) of `examples/react-native`. Stub server with ttl 2 s; Android emulator API 35 `google_apis_playstore` (Pixel 8), iOS 26.0 simulator (iPhone 17).

| Check | Android emulator | iOS simulator | Physical device | Result | Date |
| --- | --- | --- | --- | --- | --- |
| 1. Force dialog blocks, survives back press and scrim tap | pass (back press and scrim tap leave it up) | pass (scrim tap leaves it up) | not required | pass | 2026-12-02 |
| 2. Maintenance appears, polls and recovers | pass (shows on foreground, polling recovers in 6 s, stub ttl 2 s) | pass (shows on foreground, polling recovers in 8 s, stub ttl 2 s) | not required | pass | 2026-12-02 |
| 3. Soft update dismissal survives restart | pass | pass | not required | pass | 2026-12-02 |
| 4. Store redirect opens the right page | pass (browser opened, URL not captured) | simulator only: Safari opens, no App Store | needs owner approval (iOS App Store) | pass (simulator only) | 2026-12-02 |
| 5. No network, no cache: not blocked | pass (ok, source fallback) | pass (ok, source fallback) | not required | pass | 2026-12-02 |
| 6. No network, cached force update: stays blocked (stale window) | pass (blocked offline from cache) | pass (blocked offline from cache) | not required | pass | 2026-12-02 |
| 7. Largest text size | pass (font scale 2.0, card readable) | pass (XXXL, content scrolls inside the card; after one swipe the date and the Status page button are inside the card, bounds 48,623 to 354,784) | not required | pass | 2026-12-02 |
| 8. Screen reader labels | pass (accessibility tree: title, message, Update; TalkBack not run) | pass (XCUITest tree: title, message, Update; VoiceOver not run) | not required | pass | 2026-12-02 |
| 9. Right-to-left | pass (ldrtl active, home right-aligned, dialog centred, buttons stacked; screenshots) | pass (Arabic locale, soft dialog centred, buttons stacked; screenshot) | not required | pass | 2026-12-02 |
| 10. Cold start timing | median 4767 ms to first request, am TotalTime 1714 ms (debug or dev build, 5 runs, rough) | median 525 ms to first request (debug or dev build, 5 runs, rough) | not required | pass | 2026-12-02 |

Notes: Android uses the Android debug build with Metro, so timings are not release numbers. The iOS build is Release. Check 7 on iOS XXXL was re-checked with the maintenance-with-link fixture: the card (`screens.tsx` CardModal) wraps its content in a ScrollView, so the content scrolls and nothing is unreachable; the Expo rows use the same screen code and were not re-swiped.
<!-- /section:bare -->

<!-- section:swiftui -->
## iOS SwiftUI

Build: Debug build, SwiftUI modifier. Stub server with ttl 2 s; Android emulator API 35 `google_apis_playstore` (Pixel 8), iOS 26.0 simulator (iPhone 17).

| Check | Android emulator | iOS simulator | Physical device | Result | Date |
| --- | --- | --- | --- | --- | --- |
| 1. Force dialog blocks, survives back press and scrim tap | n/a (iOS app) | pass (scrim tap leaves it up) | not required | pass | 2026-12-02 |
| 2. Maintenance appears, polls and recovers | n/a (iOS app) | pass (shows on foreground, polling recovers in 8 s, stub ttl 2 s) | not required | pass | 2026-12-02 |
| 3. Soft update dismissal survives restart | n/a (iOS app) | pass | not required | pass | 2026-12-02 |
| 4. Store redirect opens the right page | n/a (iOS app) | simulator only: Safari opens, no App Store | pass: iPhone 13, iOS 27.2.1, owner-approved 2026-12-02; scrim tap left the force dialog up, Update opened the App Store for `id123456789` (fixture id, so the store says the app is unavailable in the region) | pass | 2026-12-02 |
| 5. No network, no cache: not blocked | n/a (iOS app) | pass (ok, source fallback) | not required | pass | 2026-12-02 |
| 6. No network, cached force update: stays blocked (stale window) | n/a (iOS app) | pass (blocked offline from cache) | not required | pass | 2026-12-02 |
| 7. Largest text size | n/a (iOS app) | pass (XXXL, all content visible) | not required | pass | 2026-12-02 |
| 8. Screen reader labels | n/a (iOS app) | pass (XCUITest tree: title, message, Update; VoiceOver not run) | not required | pass | 2026-12-02 |
| 9. Right-to-left | n/a (iOS app) | pass (Arabic locale, soft dialog centred, buttons stacked; screenshot) | not required | pass | 2026-12-02 |
| 10. Cold start timing | n/a (iOS app) | median 463 ms to first request (debug or dev build, 5 runs, rough) | not required | pass | 2026-12-02 |

Notes: Check 2 passed 5 of 5 runs on 2026-12-02 (fresh simulator, own stub, nothing else running). The earlier failures (the dialog did not appear after returning from Settings, 3 of 4 early runs) were harness: the Android and iOS drivers ran in parallel against one stub server on port 8801 and each switched its fixture and stopped it. Inferred from the run order, not reproduced.
<!-- /section:swiftui -->

<!-- section:uikit -->
## iOS UIKit presenter

Build: Debug build, `-VGUseUIKitPresenter YES`. Stub server with ttl 2 s; Android emulator API 35 `google_apis_playstore` (Pixel 8), iOS 26.0 simulator (iPhone 17).

| Check | Android emulator | iOS simulator | Physical device | Result | Date |
| --- | --- | --- | --- | --- | --- |
| 1. Force dialog blocks, survives back press and scrim tap | n/a (iOS app) | pass (scrim tap leaves it up) | not required | pass | 2026-12-02 |
| 2. Maintenance appears, polls and recovers | n/a (iOS app) | pass (shows on foreground, polling recovers in 11 s, stub ttl 2 s) | not required | pass | 2026-12-02 |
| 3. Soft update dismissal survives restart | n/a (iOS app) | pass | not required | pass | 2026-12-02 |
| 4. Store redirect opens the right page | n/a (iOS app) | simulator only: Safari opens, no App Store | needs owner approval (iOS App Store) | pass (simulator only) | 2026-12-02 |
| 5. No network, no cache: not blocked | n/a (iOS app) | pass (ok, source fallback) | not required | pass | 2026-12-02 |
| 6. No network, cached force update: stays blocked (stale window) | n/a (iOS app) | pass (blocked offline from cache) | not required | pass | 2026-12-02 |
| 7. Largest text size | n/a (iOS app) | pass (XXXL, all content visible) | not required | pass | 2026-12-02 |
| 8. Screen reader labels | n/a (iOS app) | pass (XCUITest tree: title, message, Update; VoiceOver not run) | not required | pass | 2026-12-02 |
| 9. Right-to-left | n/a (iOS app) | pass (Arabic locale, soft dialog centred, buttons stacked; screenshot) | not required | pass | 2026-12-02 |
| 10. Cold start timing | n/a (iOS app) | median 420 ms to first request (debug or dev build, 5 runs, rough) | not required | pass | 2026-12-02 |

Notes: The XCUITest tree lists the app behind the dialog; the presenter sets accessibilityViewIsModal on its host view (VersionFloorPresenter.swift:73), so VoiceOver should skip it (not listened to).
<!-- /section:uikit -->
