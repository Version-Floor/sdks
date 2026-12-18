<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/header-dark.svg">
  <img alt="VersionFloor" src="../assets/header-light.svg" width="360">
</picture>

# VersionFloor for iOS

## What it does

Force update, soft update and maintenance mode for Flutter, React Native, iOS and Android.

The SDK sends the app version to the decision API and shows what the server decides. It contains no rule logic, never compares versions and has no third-party dependency.

## Requirements

- iOS 15 or later, with Swift Package Manager.
- `Package.swift` also declares macOS 12, only so `swift test` runs on a development Mac. macOS is not a supported platform.

## Install

Swift Package Manager, in Xcode (File > Add Package Dependencies) or in `Package.swift`:

```swift install
.package(url: "https://github.com/Version-Floor/sdks.git", from: "0.1.0")
```

Then add the `VersionFloor` product to your app target. In a `Package.swift`, write `.product(name: "VersionFloor", package: "sdks")` in the target dependencies, because the package identity is `sdks`.

## Configure with your app keys

Configure once at launch. The testing key is used in debug builds (`#if DEBUG`) and the production key in release builds. The app keys are public identifiers, not secrets. Your app has one key for Testing and one for Production, both on the Install tab. Store builds use Production.

```swift source="sdks/examples/ios/Quickstart/QuickstartSnippets.swift#configure"
import SwiftUI
import VersionFloor

@main
struct MyApp: App {
  init() {
    #if DEBUG
    VersionFloor.configure(appKey: "<YOUR_TESTING_APP_KEY>")
    #else
    VersionFloor.configure(appKey: "<YOUR_PRODUCTION_APP_KEY>")
    #endif
  }

  var body: some Scene {
    WindowGroup {
      ContentView().versionFloor()
    }
  }
}
```

## Add the gate UI

`.versionFloor()` in the snippet above draws the force update, maintenance and soft update screens as dialogs over the view, which stays visible behind a dim scrim. The blocking ones have no close control and ignore taps on the scrim. Pass `theme:` or the `forceUpdate:`, `softUpdate:` and `maintenance:` builders to change them.

UIKit apps call `VersionFloor.configure` at launch and attach a presenter to each window scene instead:

```swift source="sdks/examples/ios/Quickstart/QuickstartSnippets.swift#uikit"
guard let windowScene = scene as? UIWindowScene else { return }
VersionFloorPresenter.attach(to: windowScene)
```

The `.versionFloor()` modifier shows the blocking dialog under a sheet or alert your app already presents, and it appears when that modal closes. Your own sheet or cover stays operable meanwhile. If the block must sit on top of your own modals, use the UIKit presenter. A force update or maintenance screen also ends keyboard focus in the host (a focused text field loses the keyboard) in both the modifier and the presenter.

## Verify the first check

Run a debug build with the testing key. The Install tab of your app changes from "Waiting for the first check" to "First check received" within a few seconds. To see a screen, publish a force update rule that matches your version to Testing.

## Custom UI with the headless API

Read the decisions as an `AsyncStream` and draw your own screens:

```swift source="sdks/examples/ios/Quickstart/QuickstartSnippets.swift#headless"
for await decision in VersionFloor.shared.decisions {
  switch decision.status {
  case .forceUpdate, .maintenance, .softUpdate: /* show your screen */ break
  case .ok: break
  }
}
```

Or `let decision = await VersionFloor.shared.check(force: true)`. Actions: `openStore()`, `openMaintenanceLink()`, `dismissSoftUpdate()`, `reset()`. For previews and tests you can build a `Decision` yourself with `Decision(status:source:shouldPrompt:update:maintenance:revision:ruleId:fetchedAt:)`, together with `UpdateInfo`, `MaintenanceInfo` and `MaintenanceLink`.

## Links

- [Quickstart](https://versionfloor.com/docs/quickstart/ios/)
- [Playground](https://versionfloor.com/playground/): try a decision without an app.
- [Licence](https://github.com/Version-Floor/sdks/blob/main/LICENSE): MIT.
- [Changelog](https://github.com/Version-Floor/sdks/blob/main/ios/CHANGELOG.md)
- [Privacy](https://github.com/Version-Floor/sdks/blob/main/PRIVACY.md): what a check sends and stores.

## Set up with a coding agent

Paste this prompt into your own coding agent. It installs the SDK and tells you what it changed, and it never needs a secret key.
Replace both key placeholders with the keys shown on the Install tab of your app, or copy the prompt from the Install tab with your keys already filled in.

```text
Add VersionFloor force update to this iOS app.

Facts about VersionFloor (do not change them):
- The server decides everything. The app never compares versions and never contains update rules. Do not write any version comparison, parsing or "is outdated" logic. The SDK reads the app version and build itself: do not pass or hardcode a version unless a step below says so. Let the SDK show its own screens.
- App keys are public identifiers and are safe in the app. Use the two keys below. Never ask me for, write down or search for a key that starts with vf_sec_; the SDK does not need it.
- The testing key is for debug builds and the production key for store builds, chosen by build mode in the snippet below.

This app in VersionFloor: iOS bundle ID not set, App Store ID not set, Android package not set. If this project's identifiers differ, stop and ask me before changing anything.

Steps:
1. Read the quickstart for iOS: https://versionfloor.com/docs/quickstart/ios/ . If you cannot fetch it, use the snippet here and the README inside the installed package.
2. Install:
// Xcode: File > Add Package Dependencies, enter https://github.com/Version-Floor/sdks.git, choose Up to Next Major Version from 0.1.0, then add the VersionFloor product to your app target.
3. Initialize exactly as below. Keep both keys; do not merge them into one.
import SwiftUI
import VersionFloor

@main
struct MyApp: App {
  init() {
    #if DEBUG
    VersionFloor.configure(appKey: "<YOUR_TESTING_APP_KEY>")
    #else
    VersionFloor.configure(appKey: "<YOUR_PRODUCTION_APP_KEY>")
    #endif
  }

  var body: some Scene {
    WindowGroup {
      ContentView().versionFloor()
    }
  }
}
4. Do not call the VersionFloor decision API yourself with these keys, for example with curl. It would register a first check although no app ran.
5. Verify: run the project's type-check or build and fix errors you caused. Then run the app in a debug build on a simulator or emulator, so the SDK makes its own first check.
6. Tell me the files you changed, anything you were unsure about, and that the first check shows under Install in the VersionFloor dashboard, as "Testing" (debug builds).
Leave the changes uncommitted. Work on a new branch only if I ask.
```

## Options

| Option | Default | Meaning |
| --- | --- | --- |
| `baseURL` | production host | Decision API host |
| `appVersion` | `CFBundleShortVersionString` | Version sent to the server |
| `buildNumber` | `CFBundleVersion` | Build sent to the server |
| `locale` | first preferred language | Locale sent to the server |
| `requestTimeout` | 5 seconds | Per request |
| `autoCheck` | `true` | One check when `configure` is called |
| `enabled` | `true` | When `false` there is no network call and the decision stays `ok` |
| `holdUntilFirstDecision` | `false` | SwiftUI only: blank view until the first decision, at most 2 seconds |
| `logLevel` | `.warning` | Logging through `os.Logger` |
| `onError` | none | Called on the main actor with every failure |

## Failure behavior

The same in all four SDKs:

- Fresh cache: used, no request. Cache is bound to app key, platform, version and build.
- No cache and the request fails: `ok`. The app keeps working.
- Cache expired and the request fails: a cached force update or maintenance stays for its stale window (`stale_cache`), then `ok`. A cached soft update or `ok` becomes `ok`.
- Malformed response or unknown status: a failed request, or `ok` for an unknown status.
- Any internal error is caught, the decision is `ok`, and the error goes to `onError`.
- One retry after 500 ms on a network error or 5xx, none on 4xx.

## Privacy

The SDK stores no identifier and tracks nothing. The package ships a privacy manifest declaring no tracking, no required-reason API use and two collected data types (Other Diagnostic Data and Product Interaction, not linked to identity, purposes App Functionality and Analytics). What a check sends and what the server keeps is in [PRIVACY.md](https://github.com/Version-Floor/sdks/blob/main/PRIVACY.md).

## Development

From `sdks/`:

```sh
swift build -Xswiftc -warnings-as-errors
swift test
xcodebuild docbuild -scheme VersionFloor -destination 'generic/platform=iOS'
ios/scripts/undocumented-symbols.sh    # public symbols without a doc comment
examples/ios/scripts/ci-tests.sh   # example hosted tests and XCUITest smoke on a throwaway simulator
```

UI sources live in `Sources/VersionFloor/UI` inside `#if canImport(UIKit)`; the platform-independent presentation model is `Sources/VersionFloor/Presentation.swift`. The example app is in [../examples/ios](../examples/ios). Releases are plain semver tags (`0.1.0`); notes come from [CHANGELOG.md](CHANGELOG.md).
