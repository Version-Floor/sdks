# Native iOS SDK

Swift package `VersionFloor`: core state machine, cache and decision client (TASK-065). SwiftUI and UIKit presentation arrive with TASK-066. `Package.swift` sits in the parent directory (`sdks/`); sources are in `Sources/VersionFloor`, tests in `Tests/VersionFloorTests`.

Supported platform: iOS 15 and later. The manifest also declares macOS 12 only so `swift test` runs on the host; macOS is not a supported consumer platform.

```sh
cd sdks
swift build -Xswiftc -warnings-as-errors
swift test
xcodebuild build -scheme VersionFloor -destination 'generic/platform=iOS'
```
