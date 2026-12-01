# Native iOS SDK

Swift package `VersionFloor`: core state machine, cache and decision client (TASK-065), and the iOS presentation (TASK-066): SwiftUI `VersionFloorView` and `.versionFloor()`, UIKit `VersionFloorPresenter.attach(to:)`. UI files live in `Sources/VersionFloor/UI` and are wrapped in `#if canImport(UIKit)`; the platform-independent presentation model is `Sources/VersionFloor/Presentation.swift`. The example app is in `../examples/ios`. `Package.swift` sits in the parent directory (`sdks/`); sources are in `Sources/VersionFloor`, tests in `Tests/VersionFloorTests`.

Supported platform: iOS 15 and later. The manifest also declares macOS 12 only so `swift test` runs on the host; macOS is not a supported consumer platform.

```sh
cd sdks
swift build -Xswiftc -warnings-as-errors
swift test
xcodebuild build -scheme VersionFloor -destination 'generic/platform=iOS'
xcodebuild test -scheme VersionFloor -destination 'platform=iOS Simulator,name=<iPhone simulator>'
```
