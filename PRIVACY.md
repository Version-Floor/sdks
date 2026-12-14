# Privacy and store disclosures

This text is guidance on the behavior of the SDKs, not legal advice. The declaration in a store listing or privacy notice stays the app publisher's. The hosted service is governed by the Terms (https://versionfloor.com/legal/terms).

## What a check sends

- The request parameters of the decision API: platform, version, build, locale and `os_version`.
- The header `X-VersionFloor-SDK: <sdk>/<version>`.
- What any HTTP request reveals: the IP address and the default `User-Agent` of the platform HTTP stack. The SDK neither sets nor changes the `User-Agent`.

## What the server keeps

- Platform, version, build, locale, SDK name and version, in an analytics data point without IP address or identifier, then in daily aggregates. Retention: 3 months in the analytics store, 90 days aggregated.
- The IP address and `User-Agent` are processed in memory by Cloudflare's network and by the decision Worker (the IP as a rate limiter key). Our code writes neither to logs, analytics, KV or the database. What Cloudflare's network and WAF keep about a request is not established.
- Cloudflare's Workers Logs attach the request URL to every stored log event and offer no setting to drop it. On the decision Worker that URL holds the public app key and the request parameters (platform, version, build, locale, `os_version`), kept for up to 7 days. No IP address, user agent, cookie, token or mail address was found in stored events (staging check, 2026-12-14).
- `os_version` is not evaluated in V1, and our code neither stores it nor writes it to a log line.

## What the SDK stores on the device

The last decision record (request key, last response, fetch time) and the soft update dismissals. `reset()` removes them.

## ePrivacy note

The check call and the stored decision record fall under Article 5(3) of the ePrivacy Directive on the publisher's side (EDPB Guidelines 2/2023). That the "strictly necessary" exemption covers them is plausible and not established. Each publisher makes that assessment for its own app.

## Per SDK

| SDK | Default `User-Agent` (captured) | Privacy manifest status |
| --- | --- | --- |
| Flutter | `Dart/3.11 (dart:io)` on Android (emulator, API 35) and on iOS (simulator, iOS 26.0), captured on 2026-12-01 from `examples/flutter` against `tools/stub-server.mjs --print-headers` (Flutter 3.41.6). The version part follows the Dart SDK of the build | The package ships no iOS code. Its iOS dependencies, resolved versions checked in the pub cache sources on 2026-12-01: `package_info_plus` 10.2.2 ships `PrivacyInfo.xcprivacy` (no tracking, no accessed API types); `shared_preferences_foundation` 2.5.7 (via `shared_preferences` 2.5.6) ships one (declares `NSPrivacyAccessedAPICategoryUserDefaults`, reason `1C8F.1`); `url_launcher_ios` 6.4.2 (via `url_launcher` 6.3.3) ships one (no tracking, no accessed API types). Apple aggregates the manifests of all pods in the app |
| React Native | `okhttp/4.9.2` on Android (emulator, API 35) and `VersionFloorBare/1 CFNetwork/3860.100.1 Darwin/24.6.0` on iOS (simulator, iOS 26.0), captured on 2026-12-02 from `examples/react-native` (React Native 0.77.3) against `tools/stub-server.mjs --print-headers`. The iOS value starts with the app's name and build and the Darwin part is the Mac host's kernel in a simulator. The Expo example (React Native 0.81.5, development build) sent `okhttp/4.12.0` on Android and `VersionFloorExpoExample/1 CFNetwork/3860.100.1 Darwin/24.6.0` on iOS, so the Android value follows the OkHttp version of the React Native release | The package ships no native code and no manifest. Optional peers with iOS code, versions of the example apps, checked in the installed package sources on 2026-12-02: `@react-native-async-storage/async-storage` 2.2.0 ships `ios/PrivacyInfo.xcprivacy`; `react-native-device-info` 15.0.2 ships `ios/PrivacyInfo.xcprivacy`; `expo-application` 7.0.8 ships `ios/PrivacyInfo.xcprivacy`; `expo-localization` 17.0.9 ships `ios/PrivacyInfo.xcprivacy`. The declared contents of each manifest were not read. Apple aggregates the manifests of all pods in the app |
| iOS | `VersionFloorExample/1 CFNetwork/3860.100.1 Darwin/24.6.0` from the iOS 26.0 simulator, captured on 2026-12-02 from `examples/ios` against `tools/stub-server.mjs --print-headers` (the first part matches the example app's name and its build number 1; the Darwin part is the Mac host's kernel in a simulator, a device shows its own; the format is not documented by us) | Shipped: `ios/Sources/VersionFloor/PrivacyInfo.xcprivacy`, declared as a package resource. No tracking, no tracking domains, no accessed API types. Collected data types (owner decision 3-A, 2026-12-02): `NSPrivacyCollectedDataTypeOtherDiagnosticData` and `NSPrivacyCollectedDataTypeProductInteraction`, each not linked, not tracking, purposes `NSPrivacyCollectedDataTypePurposeAppFunctionality` and `NSPrivacyCollectedDataTypePurposeAnalytics`; see "App Store privacy labels". Source audit on 2026-12-02: no use of the five required-reason API categories (user defaults, file timestamps, system boot time, disk space, active keyboards); the SDK reads and writes one file in Application Support with `Data` and `FileManager`. A unit test reads the manifest from the module bundle |
| Android | `Dalvik/2.1.0 (Linux; U; Android 15; sdk_gphone64_arm64 Build/AP31.240517.022)` from the API 35 `google_apis_playstore` arm64 emulator, captured on 2026-12-02 from `examples/android` against `tools/stub-server.mjs --print-headers` (`HttpURLConnection`; the SDK sets no `User-Agent`). The Android version, the device model and the build id come from the device, so each device shows its own | Not applicable. The AAR ships no privacy manifest and, as far as we know, Android has no manifest format that an SDK ships (our reading, not checked against a Google page); the disclosure is the Data safety form, see the next section. The core AAR depends on `kotlinx-coroutines`, `lifecycle-process` and the Kotlin standard library only, none of which this SDK uses to read device or user identifiers |

## App Store privacy labels

Quotations are from Apple's page "App privacy details on the App Store" (https://developer.apple.com/app-store/app-privacy-details/), read on 2026-12-02. Everything marked "our reading" is our interpretation, not Apple's. The declaration in App Store Connect is the app publisher's.

Apple's definition of "collect":

> "Collect" refers to transmitting data off the device in a way that allows you and/or your third-party partners to access it for a period longer than what is necessary to service the transmitted request in real time.

Apple also says: "You'll need to provide information about your app's privacy practices, including the practices of third-party partners whose code you integrate into your app, in App Store Connect." The SDK is such code.

**IP address.** Apple's page says that if "an authentication token or IP address is sent on a server call and not retained, or if data is sent to your servers then immediately discarded after servicing the request, you do not need to disclose this in your answers in App Store Connect." Our reading: the decision Worker uses the IP address in memory as a rate limiter key and our code writes it nowhere (see "What the server keeps"), so by this sentence it does not need a disclosure. What Cloudflare's network keeps about a request is not established, so this reading holds only for our own code.

**Version and locale.** The platform, app version, build, locale and SDK version of a check are kept in one analytics data point per check (3 months), and the platform, app version and status in daily counts (`usage_daily`, 90 days). `os_version` is not kept. Our reading: that is retention longer than servicing the request, so it is "collected" under the definition above. None of Apple's optional disclosure criteria apply, because a check runs on every start and foreground, which is not "infrequent". Apple's page does not name app version or locale in any data type, so the mapping below is ours.

**Proposed label (our reading, to be confirmed by the publisher), also declared in the SDK's privacy manifest:**

- "Other Diagnostic Data" (Apple: "Any other data collected for the purposes of measuring technical diagnostics related to the app"): the app version, build, platform, locale and SDK version of each check.
- "Product Interaction" (Apple: "Such as app launches, taps, clicks, ..."): our reading is that a check runs on start and on every foreground, so the per check records and the daily check counts measure app launches.
- Purposes for both: "App Functionality" (Apple: "Such as to authenticate the user, enable features, prevent fraud, implement security measures, ensure server up-time, minimize app crashes, improve scalability and performance, or perform customer support"), because the check decides which screen the app shows, and "Analytics" (Apple: "Using data to evaluate user behavior, including to understand the effectiveness of existing product features, plan new features, or measure audience size or characteristics"), because the dashboard shows the publisher checks per day by app version (`apps/dashboard/src/features/usage`).
- Not linked to the user, not used for tracking, for both types.

Manifest values (constants checked on Apple's pages for `NSPrivacyCollectedDataType` and `NSPrivacyCollectedDataTypePurposes`, read on 2026-12-02): `NSPrivacyCollectedDataTypeOtherDiagnosticData` and `NSPrivacyCollectedDataTypeProductInteraction`, `NSPrivacyCollectedDataTypeLinked` false, `NSPrivacyCollectedDataTypeTracking` false, purposes `NSPrivacyCollectedDataTypePurposeAppFunctionality` and `NSPrivacyCollectedDataTypePurposeAnalytics`. Apple aggregates the SDK's manifest into the app's privacy report, so the publisher sees these entries there.

- Not linked: Apple says data is often linked "unless specific privacy protections are put in place before collection to de-identify or anonymize it", for example "Stripping data of any direct identifiers, such as user ID or name, before collection". The data point has no identifier and no IP address. Whether the aggregate counts as de-identified in Apple's sense is our reading.
- Not tracking: Apple defines tracking as "linking data collected from your app about a particular end-user or device, such as a user ID, device ID, or profile, with Third-Party Data for targeted advertising or advertising measurement purposes, or sharing data collected from your app about a particular end-user or device with a data broker." The SDK does neither, and the manifest declares no tracking.
- The soft update dismissal and the cached decision stay on the device and are never sent to a server, so under Apple's "only on device" rule they are not "collected".

## Google Play Data safety

Quotations are from Google's page "Provide information for Google Play's Data safety section" (https://support.google.com/googleplay/android-developer/answer/10787469), read on 2026-12-02 through a page fetch tool, so check the wording against the live page before a release. Everything marked "our reading" is our interpretation, not Google's. The form is filled in by the app publisher; this section only gives the facts and a proposed answer.

Google's definitions: "Collect" means "transmitting data from your app off a user's device." "Sharing" refers to "transferring user data collected from your app to a third party."

**Ephemeral processing.** Google says: "User data transmitted off device that is processed ephemerally needs to be included in your form response" "but if it meets the standard below, it will **not** be disclosed in your app's Data safety section on Google Play." The standard: "Processing data "ephemerally" means accessing and using it while the data is only stored in memory", and it must be "retained for no longer than necessary to service the specific request in real-time." So an ephemeral item is answered in the form (as ephemeral) and does not appear on the store listing. This matches the reading of the SDK privacy rules.

**IP address.** Google says: "you should disclose your collection, use and sharing of IP addresses based on their particular usage" and "where developers use IP addresses as a means to determine location, then that data type should be declared." Our reading: the decision Worker uses the IP address in memory as a rate limiter key and our code writes it nowhere (see "What the server keeps"), so it is processed ephemerally and is answered as ephemeral. It is not used to infer location. What Cloudflare's network keeps about a request is not established, so this reading holds only for our own code.

**Version, build, platform and locale.** The server keeps them in an analytics data point and in daily aggregates (3 months and 90 days), without an identifier or IP address. Our reading: that is retention beyond servicing the request, so it is "collected" and is declared. Google's data types under "App info and performance" are "Crash logs", "Diagnostics" ("Information about the performance of your app. For example battery life, loading time, latency, framerate") and "Other app performance data" ("Any other app performance data not listed here."). Google's list names no type for app version or locale. Our reading: the closest and most conservative choice is "Other app performance data"; a publisher may judge it differently. "Device or other IDs" ("Identifiers that relate to an individual device, browser or app") does not apply because the SDK sends no identifier. The internal privacy review expected "App info and performance"; this reading agrees with the category and adds the type.

**Proposed answers (our reading, to be confirmed by the publisher):**

| Form question | Answer for the SDK's data |
| --- | --- |
| Collected or shared | Collected, not shared. Sharing excludes "Transferring user data to a "service provider" that processes it on behalf of the developer." Our reading: the VersionFloor service is such a provider for the publisher; whether it is one depends on the publisher's agreement with us, so that part is the publisher's |
| Data type | App info and performance, "Other app performance data" (version, build, platform, locale of a check) |
| Ephemeral | The IP address and `User-Agent` of a check |
| Purposes (Google: "App functionality" is "Used for features that are available in the app"; "Analytics" is "Used to collect data about how users use the app or how it performs") | App functionality, because the check decides which screen the app shows, and Analytics, because the dashboard shows the publisher checks per day by app version. This matches the purposes in the iOS privacy manifest |
| Required or optional | Required. Google says: "If your app's primary functionality requires the data type, you should declare that data as "required."" Whether a check is primary functionality is the publisher's call; the SDK can be switched off with `enabled(false)`, which sends nothing |
| Encrypted in transit | Yes when the base URL is `https`, which is the default. The form asks: "Whether or not all of the user data collected by your app is encrypted in transit." An app that points the SDK at an `http` host cannot answer yes |
| Deletion requests | The form asks: "Whether or not you provide a way for users to request that their data is deleted." The data has no user or device identifier, so it cannot be looked up per user. How to answer is the publisher's decision; not established what Google expects for data that cannot be linked to a user |

Google says the publisher must "reflect data collection or sharing carried out by such third-party code in the Data safety form for your app", and that publishers may "refer to your SDK providers' published Data safety information". Google also publishes an optional structure for SDK providers; its fields (read on 2026-12-02): the SDK's name, the data types it accesses and collects, per type whether access is required or optional, whether the data leaves the device and the purposes, whether it is passed to other third parties, whether it is encrypted in transit and whether deletion can be requested. The table above covers those fields for this SDK. The SDK stores the last decision and the soft update dismissals on the device only and never sends them, so under "Collect" they are not collected.
