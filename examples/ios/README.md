# iOS example app

SwiftUI app with one screen using `.versionFloor()`, linked to the local package (`../..`). iOS 15 or later, Xcode 26.

Launch arguments: `-VGBaseURL <url>`, `-VGAppKey <key>`, `-VGAppVersion <version>`, `-VGUseUIKitPresenter YES` (uses `VersionFloorPresenter` instead of the modifier), `-VGForceCheckOnActive YES` (forces a check whenever the scene becomes active, for UI tests). `NSAllowsLocalNetworking` is on, so it can reach a local Worker or the stub server.

```sh
# from sdks/
node tools/stub-server.mjs --port 8799 --fixture force_update &
xcodebuild build -project examples/ios/VersionFloorExample.xcodeproj -scheme VersionFloorExample \
  -destination 'platform=iOS Simulator,name=<iPhone simulator>' -derivedDataPath /tmp/vf-example
xcrun simctl boot '<iPhone simulator>'
xcrun simctl install booted /tmp/vf-example/Build/Products/Debug-iphonesimulator/VersionFloorExample.app
xcrun simctl launch booted com.versionfloor.example -VGBaseURL http://127.0.0.1:8799 -VGAppVersion 1.0.0
# the same with the UIKit presenter
xcrun simctl launch booted com.versionfloor.example -VGBaseURL http://127.0.0.1:8799 -VGAppVersion 1.0.0 -VGUseUIKitPresenter YES
```

Switch the screen with `curl 'http://127.0.0.1:8799/__set?fixture=maintenance_with_link'` (or `soft_update`) and relaunch with another `-VGAppVersion`, because the previous response stays cached for its `ttl_seconds` for the same version. The `Reset` button clears the cache.

`xcodebuild test -project examples/ios/VersionFloorExample.xcodeproj -scheme VersionFloorExample -destination 'platform=iOS Simulator,name=<iPhone simulator>'` runs the presenter tests, which need a real window scene and therefore run inside this app.

`scripts/ui-smoke.sh` runs the XCUITest smoke (`VersionFloorExampleUITests`) against `tools/stub-server.mjs` on a free port and a throwaway simulator, and removes both when it ends. It uses its own scheme, `VersionFloorExampleUITests`, so the unit test command above does not need a stub.

`scripts/ci-tests.sh` runs both the hosted tests and the UI smoke on one throwaway simulator; the iOS CI job calls it.

The `QuickstartSnippets` target (a static library, `Quickstart/`) compiles the docs snippets in `Quickstart/QuickstartSnippets.swift`; the app target depends on it, so every scheme build checks them.
