<picture>
  <source media="(prefers-color-scheme: dark)" srcset="../assets/header-dark.svg">
  <img alt="VersionFloor" src="../assets/header-light.svg" width="360">
</picture>

# VersionFloor for iOS

Force update, soft update and maintenance screens for iOS apps, driven by a hosted policy. The SDK sends the app version to the decision API and shows what the server decides. It contains no rule logic and has no third-party dependency.

Requirements: iOS 15 or later. `Package.swift` also declares macOS 12, only so `swift test` runs on a development Mac; macOS is not a supported platform.

## Install

Swift Package Manager, in Xcode (File > Add Package Dependencies) or in `Package.swift`:

```swift
.package(url: "https://example.invalid/versionfloor-ios.git", from: "0.1.0")  // placeholder URL
```

Then add the `VersionFloor` product to your app target.

## Use

Configure once at launch with your public app key:

```swift
import SwiftUI
import VersionFloor

@main
struct MyApp: App {
    init() { VersionFloor.configure(appKey: "vf_pub_...") }

    var body: some Scene {
        WindowGroup { ContentView().versionFloor() }
    }
}
```

`.versionFloor()` draws the force update, maintenance and soft update screens as dialogs over the view, which stays visible behind a dim scrim. The blocking ones have no close control and ignore taps on the scrim. Pass `theme:` or the `forceUpdate:`, `softUpdate:` and `maintenance:` builders to change them.

UIKit apps attach a presenter to each window scene instead:

```swift
VersionFloorPresenter.attach(to: windowScene, theme: VersionFloorTheme())
```

The `.versionFloor()` modifier shows the blocking dialog under a sheet or alert your app already presents, and it appears when that modal closes. Your own sheet or cover stays operable meanwhile, so it can still be closed. If the block must sit on top of your own modals, use the UIKit presenter. A force update or maintenance screen also ends keyboard focus in the host (a focused text field loses the keyboard) in both the modifier and the presenter.

For previews and tests you can build a `Decision` yourself with `Decision(status:source:shouldPrompt:update:maintenance:revision:ruleId:fetchedAt:)`, together with `UpdateInfo`, `MaintenanceInfo` and `MaintenanceLink`, and pass it to a custom screen builder or a preview.

Headless use, with your own UI:

```swift
for await decision in VersionFloor.shared.decisions {
    switch decision.status {
    case .forceUpdate, .maintenance, .softUpdate: /* show your screen */ break
    case .ok: break
    }
}
// or: let decision = await VersionFloor.shared.check(force: true)
```

Actions: `openStore()`, `openMaintenanceLink()`, `dismissSoftUpdate()`, `reset()`.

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

The same in all four SDKs ([plan 05, section 12](../../docs/plan/05-SECURITY-AND-RELIABILITY.md#failure-behavior)):

- Fresh cache: used, no request. Cache is bound to app key, platform, version and build.
- No cache and the request fails: `ok`. The app keeps working.
- Cache expired and the request fails: a cached force update or maintenance stays for its stale window (`stale_cache`), then `ok`. A cached soft update or `ok` becomes `ok`.
- Malformed response or unknown status: a failed request, or `ok` for an unknown status.
- Any internal error is caught, the decision is `ok`, and the error goes to `onError`.
- One retry after 500 ms on a network error or 5xx, none on 4xx.

## Privacy

The SDK stores no identifier and tracks nothing. The package ships a privacy manifest declaring no tracking, no required-reason API use and two collected data types (Other Diagnostic Data and Product Interaction, not linked to identity, purposes App Functionality and Analytics). What a check sends and what the server keeps is in [PRIVACY.md](../PRIVACY.md).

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
