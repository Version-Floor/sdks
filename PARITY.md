# Parity checklist

Cell values: `todo`, `done` or `n/a` with a reason. An SDK is at parity when every row is `done` or `n/a` (06 section 6.1 of the plan). All cells start as `todo`.

## Capabilities (06 section 3)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| configure(appKey, options) | todo | todo | todo | todo |
| Option baseUrl | todo | todo | todo | todo |
| Option appVersion | todo | todo | todo | todo |
| Option buildNumber | todo | todo | todo | todo |
| Option locale | todo | todo | todo | todo |
| Option requestTimeout (default 5 s) | todo | todo | todo | todo |
| Option autoCheck (default true) | todo | todo | todo | todo |
| Option enabled (default true) | todo | todo | todo | todo |
| Option holdUntilFirstDecision (default false) | todo | todo | todo | todo |
| Option logLevel (default warning) | todo | todo | todo | todo |
| Option onError | todo | todo | todo | todo |
| check with force | todo | todo | todo | todo |
| Concurrent check calls share one request | todo | todo | todo | todo |
| Current decision | todo | todo | todo | todo |
| Change stream | todo | todo | todo | todo |
| Action openStore | todo | todo | todo | todo |
| Action dismissSoftUpdate | todo | todo | todo | todo |
| Action openMaintenanceLink | todo | todo | todo | todo |
| Action reset | todo | todo | todo | todo |
| Gate component | todo | todo | todo | todo |
| Theming | todo | todo | todo | todo |
| Per-state custom builders | todo | todo | todo | todo |
| Decision field status | todo | todo | todo | todo |
| Decision field source | todo | todo | todo | todo |
| Decision field shouldPrompt | todo | todo | todo | todo |
| Decision field update | todo | todo | todo | todo |
| Decision field maintenance | todo | todo | todo | todo |
| Decision field revision | todo | todo | todo | todo |
| Decision field ruleId | todo | todo | todo | todo |
| Decision field fetchedAt | todo | todo | todo | todo |

## Rules (06 sections 4 and 5)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| Trigger: on configure when autoCheck | todo | todo | todo | todo |
| Trigger: every transition to foreground | todo | todo | todo | todo |
| Trigger: timer of ttl_seconds while a maintenance screen is visible | todo | todo | todo | todo |
| Exactly one retry after 500 ms on network error, timeout or 5xx, none on 4xx or 429 | todo | todo | todo | todo |
| Initial decision ok with source fallback | todo | todo | todo | todo |
| holdUntilFirstDecision in the gate component with its 2 second cap | todo | todo | todo | todo |
| reset() clears the record including dismissals | todo | todo | todo | todo |
| HTTP cache bypass | todo | todo | todo | todo |
| X-VersionGate-SDK header | todo | todo | todo | todo |
| os_version request parameter (sent on every check, platform OS version string, not in the cache request key, no override option) | todo | todo | todo | todo |
| Main-thread delivery | todo | todo | todo | todo |
| Never throws | todo | todo | todo | todo |
| URL scheme allowlist (https, itms-apps, market) | todo | todo | todo | todo |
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
| Scenarios: normal responses for each status | todo | todo | todo | todo |
| Scenarios: unsupported and boundary versions | todo | todo | todo | todo |
| Scenarios: scheduled rule transition through ttl_seconds | todo | todo | todo | todo |
| Scenarios: maintenance start, polling and recovery | todo | todo | todo | todo |
| Scenarios: maintenance with force update pending | todo | todo | todo | todo |
| Scenarios: network error, timeout, 429 and 5xx with and without cache | todo | todo | todo | todo |
| Scenarios: stale window boundaries for force and maintenance | todo | todo | todo | todo |
| Scenarios: cache expiry | todo | todo | todo | todo |
| Scenarios: app version change | todo | todo | todo | todo |
| Scenarios: clock rollback | todo | todo | todo | todo |
| Scenarios: malformed and hostile responses | todo | todo | todo | todo |
| Scenarios: soft update dismissal and re-prompt | todo | todo | todo | todo |
| Scenarios: localization passthrough | todo | todo | todo | todo |
| Scenarios: platform field differences (build absent) | todo | todo | todo | todo |

## Budgets (06 section 8)

| Row | Flutter | React Native | iOS | Android |
| --- | --- | --- | --- | --- |
| Main-thread work at configure under 5 ms, no synchronous disk or network IO | todo | todo | todo | todo |
| Added size (Android core AAR under 150 KB, iOS under 300 KB, React Native under 30 KB minified, Flutter Dart only) | todo | todo | todo | todo |
| One request per check, response under 2 KB | todo | todo | todo | todo |
| Zero third-party runtime dependencies in the native cores | todo | todo | todo | todo |
