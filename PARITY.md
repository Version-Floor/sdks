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
| Gate component | todo | todo | todo | todo |
| Theming | todo | todo | todo | todo |
| Per-state custom builders | todo | todo | todo | todo |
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
| Trigger: every transition to foreground | todo | todo | todo | todo |
| Trigger: timer of ttl_seconds while a maintenance screen is visible | todo | todo | todo | todo |
| Exactly one retry after 500 ms on network error, timeout or 5xx, none on 4xx or 429 | done | todo | todo | todo |
| Initial decision ok with source fallback | done | todo | todo | todo |
| holdUntilFirstDecision in the gate component with its 2 second cap | todo | todo | todo | todo |
| reset() clears the record including dismissals | done | todo | todo | todo |
| HTTP cache bypass | done | todo | todo | todo |
| X-VersionGate-SDK header | done | todo | todo | todo |
| os_version request parameter (sent on every check, platform OS version string, not in the cache request key, no override option) | done | todo | todo | todo |
| Main-thread delivery | done | todo | todo | todo |
| Never throws | done | todo | todo | todo |
| URL scheme allowlist (https, itms-apps, market) | done | todo | todo | todo |
| Default screen: force update | todo | todo | todo | todo |
| Default screen: maintenance | todo | todo | todo | todo |
| Default screen: soft update | todo | todo | todo | todo |
| Screen reader labels | todo | todo | todo | todo |
| Dynamic text size | todo | todo | todo | todo |
| Right-to-left layout | todo | todo | todo | todo |
| Touch target minimum (44 pt, 48 dp) | todo | todo | todo | todo |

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

- `os_version`: the SDK sends the first 32 characters of the trimmed `Platform.operatingSystemVersion`, read behind an injectable reader. The strings below come from the Dart runtime source (`runtime/bin/platform_macos.cc` and `platform_linux.cc` on `main`), not from a device run; the example app of TASK-060 must confirm them on a simulator and an emulator.
  - iOS: `NSProcessInfo operatingSystemVersionString`, for example `Version 17.4 (Build 21E213)` (27 characters).
  - Android: the system property `ro.build.display.id` (a build id such as `UP1A.231005.007`, not the `14` of the native SDK); the runtime returns null when the property is empty, which the SDK treats as omitted.
- Response size rule: a body over 65,536 bytes is invalid (contract kit rule). It is not in 06 section 4 yet; the owner decision is open.
- Runtime dependencies use caret ranges, as a library must: `shared_preferences` `^2.5.4` keeps the Flutter 3.38 floor (2.5.6 needs Flutter 3.41).
- Rows still `todo` for Flutter belong to TASK-060 (gate, screens, lifecycle, polling), TASK-061 (size and publishing) or need a measurement (configure under 5 ms).
