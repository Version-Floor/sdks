# Privacy and store disclosures

This text is guidance on the behavior of the SDKs, not legal advice. The declaration in a store listing or privacy notice stays the app publisher's. The hosted service is governed by the Terms (https://example.invalid/terms, placeholder URL).

## What a check sends

- The request parameters of the decision API: platform, version, build, locale and `os_version`.
- The header `X-VersionFloor-SDK: <sdk>/<version>`.
- What any HTTP request reveals: the IP address and the default `User-Agent` of the platform HTTP stack. The SDK neither sets nor changes the `User-Agent`.

## What the server keeps

- Platform, version, build, locale, SDK name and version, in an analytics data point without IP address or identifier, then in daily aggregates. Retention: 3 months in the analytics store, 90 days aggregated.
- The IP address and `User-Agent` are processed in memory by Cloudflare's network and by the decision Worker (the IP as a rate limiter key). Our code writes neither to logs, analytics, KV or the database. What Cloudflare's network and WAF keep about a request is not established.
- `os_version` is neither evaluated, stored nor logged in V1.

## What the SDK stores on the device

The last decision record (request key, last response, fetch time) and the soft update dismissals. `reset()` removes them.

## ePrivacy note

The check call and the stored decision record fall under Article 5(3) of the ePrivacy Directive on the publisher's side (EDPB Guidelines 2/2023). That the "strictly necessary" exemption covers them is plausible and not established. Publishers decide with their own counsel.

## Per SDK

| SDK | Default `User-Agent` (captured) | Privacy manifest status |
| --- | --- | --- |
| Flutter | `Dart/3.11 (dart:io)` on Android (emulator, API 35) and on iOS (simulator, iOS 26.0), captured on 2026-12-01 from `examples/flutter` against `tools/stub-server.mjs --print-headers` (Flutter 3.41.6). The version part follows the Dart SDK of the build | The package ships no iOS code. Its iOS dependencies, resolved versions checked in the pub cache sources on 2026-12-01: `package_info_plus` 10.2.2 ships `PrivacyInfo.xcprivacy` (no tracking, no accessed API types); `shared_preferences_foundation` 2.5.7 (via `shared_preferences` 2.5.6) ships one (declares `NSPrivacyAccessedAPICategoryUserDefaults`, reason `1C8F.1`); `url_launcher_ios` 6.4.2 (via `url_launcher` 6.3.3) ships one (no tracking, no accessed API types). Apple aggregates the manifests of all pods in the app |
| React Native | todo | todo |
| iOS | todo | todo |
| Android | todo | todo |

## App Store privacy labels

To be written in TASK-067.

## Google Play Data safety

To be written in TASK-070.
