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
| iOS | `VersionFloorExample/1 CFNetwork/3860.100.1 Darwin/24.6.0` from the iOS 26.0 simulator, captured on 2026-12-02 from `examples/ios` against `tools/stub-server.mjs --print-headers` (the first part matches the example app's name and its build number 1; the Darwin part is the Mac host's kernel in a simulator, a device shows its own; the format is not documented by us) | Shipped: `ios/Sources/VersionFloor/PrivacyInfo.xcprivacy`, declared as a package resource. No tracking, no tracking domains, no collected data types, no accessed API types. Source audit on 2026-12-02: no use of the five required-reason API categories (user defaults, file timestamps, system boot time, disk space, active keyboards); the SDK reads and writes one file in Application Support with `Data` and `FileManager`. A unit test reads the manifest from the module bundle |
| Android | todo | todo |

## App Store privacy labels

Quotations are from Apple's page "App privacy details on the App Store" (https://developer.apple.com/app-store/app-privacy-details/), read on 2026-12-02. Everything marked "our reading" is our interpretation, not Apple's. The declaration in App Store Connect is the app publisher's.

Apple's definition of "collect":

> "Collect" refers to transmitting data off the device in a way that allows you and/or your third-party partners to access it for a period longer than what is necessary to service the transmitted request in real time.

Apple also says: "You'll need to provide information about your app's privacy practices, including the practices of third-party partners whose code you integrate into your app, in App Store Connect." The SDK is such code.

**IP address.** Apple's page says that if "an authentication token or IP address is sent on a server call and not retained, or if data is sent to your servers then immediately discarded after servicing the request, you do not need to disclose this in your answers in App Store Connect." Our reading: the decision Worker uses the IP address in memory as a rate limiter key and our code writes it nowhere (see "What the server keeps"), so by this sentence it does not need a disclosure. What Cloudflare's network keeps about a request is not established, so this reading holds only for our own code.

**Version and locale.** The platform, app version, build and locale of a check are kept in an analytics data point and in daily aggregates (3 months and 90 days). Our reading: that is retention longer than servicing the request, so it is "collected" under the definition above, and the conservative label is the diagnostics category. Apple lists "Other Diagnostic Data" as "Any other data collected for the purposes of measuring technical diagnostics related to the app". Apple's page does not name app version or locale in any data type, so this mapping is ours.

**Proposed label (our reading, to be confirmed by the publisher):** data type "Other Diagnostic Data", purpose "App Functionality" (Apple: "Such as to authenticate the user, enable features, prevent fraud, implement security measures, ensure server up-time, minimize app crashes, improve scalability and performance, or perform customer support"), not linked to the user, not used for tracking.

- Not linked: Apple says data is often linked "unless specific privacy protections are put in place before collection to de-identify or anonymize it", for example "Stripping data of any direct identifiers, such as user ID or name, before collection". The data point has no identifier and no IP address. Whether the aggregate counts as de-identified in Apple's sense is our reading.
- Not tracking: Apple defines tracking as "linking data collected from your app about a particular end-user or device, such as a user ID, device ID, or profile, with Third-Party Data for targeted advertising or advertising measurement purposes, or sharing data collected from your app about a particular end-user or device with a data broker." The SDK does neither, and the manifest declares no tracking.
- The soft update dismissal and the cached decision stay on the device and are never sent to a server, so under Apple's "only on device" rule they are not "collected".

## Google Play Data safety

To be written in TASK-070.
