# Parity checklist

Cell values: `todo`, `done` or `n/a` with a reason. An SDK is at parity when every row is `done` or `n/a` (06 section 6.1 of the plan). All cells start as `todo`.

## Capabilities (06 section 3)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| configure(appKey, options) | done | todo | todo | todo |
| Option baseUrl | done | todo | todo | todo |
| Option appVersion | done | todo | todo | todo |
| Option buildNumber | done | todo | todo | todo |
| Option locale | done | todo | todo | todo |
| Option requestTimeout (default 5 s) | done | todo | todo | todo |
| Option autoCheck (default true) | done | todo | todo | todo |
| Option enabled (default true) | done | todo | todo | todo |
| Option holdUntilFirstDecision (default false) | done | todo | todo | todo |
| Option logLevel (default warning) | done | todo | todo | todo |
| Option onError | done | todo | todo | todo |
| check with force | done | todo | todo | todo |
| Concurrent check calls share one request | done | todo | todo | todo |
| Current decision | done | todo | todo | todo |
| Change stream | done | todo | todo | todo |
| Action openStore | done | todo | todo | todo |
| Action dismissSoftUpdate | done | todo | todo | todo |
| Action openMaintenanceLink | done | todo | todo | todo |
| Action reset | done | todo | todo | todo |
| Gate component | done | todo | todo | todo |
| Theming | done | todo | todo | todo |
| Per-state custom builders | done | todo | todo | todo |
| Decision field status | done | todo | todo | todo |
| Decision field source | done | todo | todo | todo |
| Decision field shouldPrompt | done | todo | todo | todo |
| Decision field update | done | todo | todo | todo |
| Decision field maintenance | done | todo | todo | todo |
| Decision field revision | done | todo | todo | todo |
| Decision field ruleId | done | todo | todo | todo |
| Decision field fetchedAt | done | todo | todo | todo |

## Rules (06 sections 4 and 5)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| Trigger: on configure when autoCheck | done | todo | todo | todo |
| Trigger: every transition to foreground | done | todo | todo | todo |
| Trigger: timer of ttl_seconds while a maintenance screen is visible | done | todo | todo | todo |
| Exactly one retry after 500 ms on network error, timeout or 5xx, none on 4xx or 429 | done | todo | todo | todo |
| Initial decision ok with source fallback | done | todo | todo | todo |
| holdUntilFirstDecision in the gate component with its 2 second cap | done | todo | todo | todo |
| reset() clears the record including dismissals | done | todo | todo | todo |
| HTTP cache bypass | done | todo | todo | todo |
| X-VersionFloor-SDK header | done | todo | todo | todo |
| os_version request parameter (sent on every check, platform OS version string, not in the cache request key, no override option) | done | todo | todo | todo |
| Main-thread delivery | done | todo | todo | todo |
| Never throws | done | todo | todo | todo |
| URL scheme allowlist (https, itms-apps, market) | done | todo | todo | todo |
| Default screen: force update | done | todo | todo | todo |
| Default screen: maintenance | done | todo | todo | todo |
| Default screen: soft update | done | todo | todo | todo |
| Screen reader labels | done | todo | todo | todo |
| Dynamic text size | done | todo | todo | todo |
| Right-to-left layout | done | todo | todo | todo |
| Touch target minimum (44 pt, 48 dp) | done | todo | todo | todo |

## Scenario groups (06 section 6.2)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| Scenarios: normal responses for each status | done | todo | todo | todo |
| Scenarios: unsupported and boundary versions | done | todo | todo | todo |
| Scenarios: scheduled rule transition through ttl_seconds | done | todo | todo | todo |
| Scenarios: maintenance start, polling and recovery | done | todo | todo | todo |
| Scenarios: maintenance with force update pending | done | todo | todo | todo |
| Scenarios: network error, timeout, 429 and 5xx with and without cache | done | todo | todo | todo |
| Scenarios: stale window boundaries for force and maintenance | done | todo | todo | todo |
| Scenarios: cache expiry | done | todo | todo | todo |
| Scenarios: app version change | done | todo | todo | todo |
| Scenarios: clock rollback | done | todo | todo | todo |
| Scenarios: malformed and hostile responses | done | todo | todo | todo |
| Scenarios: soft update dismissal and re-prompt | done | todo | todo | todo |
| Scenarios: localization passthrough | done | todo | todo | todo |
| Scenarios: platform field differences (build absent) | done | todo | todo | todo |

## Budgets (06 section 8)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| Main-thread work at configure under 5 ms, no synchronous disk or network IO | todo | todo | todo | todo |
| Added size (Android core AAR under 150 KB, iOS under 300 KB, React Native under 30 KB minified, Flutter Dart only) | todo | todo | todo | todo |
| One request per check, response under 2 KB | todo | todo | todo | todo |
| Zero third-party runtime dependencies in the native cores | todo | todo | todo | todo |

## Flutter notes

- `os_version`: the SDK sends the first 32 characters of the trimmed `Platform.operatingSystemVersion`, read behind an injectable reader. Confirmed on 2026-11-29 from the example app of TASK-060, read from the request query received by a local capture server:
  - iOS (simulator, iOS 26.0): `NSProcessInfo operatingSystemVersionString`, sent as `os_version=Version 26.0 (Build 23A343)` (27 characters).
  - Android (emulator, API 35 `google_apis_playstore` arm64): the system property `ro.build.display.id`, sent as `os_version=AP31.240517.022`, the same value as `adb shell getprop ro.build.display.id`; `ro.build.version.release` on that image is `15`, which is not what is sent. The runtime returns null when the property is empty, which the SDK treats as omitted.
- Response size rule: a body over 65,536 bytes is invalid (contract kit rule). It is not in 06 section 4 yet; the owner decision is open.
- Runtime dependencies use caret ranges, as a library must: `shared_preferences` `^2.5.4` keeps the Flutter 3.38 floor (2.5.6 needs Flutter 3.41).
- Rows still `todo` for Flutter belong to TASK-061 (size and publishing) or need a measurement (configure under 5 ms).
- Back handling: the scope sits above the `Navigator`, where `PopScope` has no route to register with. It consumes Android back through a `WidgetsBindingObserver`, tells the platform it handles back with `NavigationNotification`, and registers a `PopEntry` with `canPop` false on the top route of every host Navigator, so back pops no host route under a screen (tests in `test/ui/version_floor_scope_test.dart`). Checked on the API 35 emulator: back leaves the force update screen in the foreground.
- Foreground trigger: `VersionFloor` itself listens for resume (an `AppLifecycleListener` registered in a microtask after `configure`, so headless apps get it too); the scope only pauses the maintenance timer while the app is hidden or paused. Under a blocking screen the host is wrapped in `ExcludeFocus`, so keyboard input no longer reaches it.
- `VersionFloor.instance.cacheTtl` and `firstResolved` are extra getters the scope needs (TTL of the last response, first check finished); they are not part of the cross-SDK surface.
