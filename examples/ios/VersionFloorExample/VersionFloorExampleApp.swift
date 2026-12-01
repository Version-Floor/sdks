import SwiftUI
import VersionFloor

/// Launch arguments: -VGBaseURL, -VGAppKey, -VGAppVersion, -VGUseUIKitPresenter YES, -VGForceCheckOnActive YES.
enum ExampleConfig {
    static var defaults: UserDefaults { .standard }
    static let usesPresenter = defaults.bool(forKey: "VGUseUIKitPresenter")
    static let forceCheckOnActive = defaults.bool(forKey: "VGForceCheckOnActive")

    static func configure() {
        let baseURL = defaults.string(forKey: "VGBaseURL").flatMap(URL.init(string:))
            ?? VersionFloorOptions.defaultBaseURL
        let appKey = defaults.string(forKey: "VGAppKey") ?? "vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2"
        VersionFloor.configure(
            appKey: appKey,
            options: VersionFloorOptions(
                baseURL: baseURL, appVersion: defaults.string(forKey: "VGAppVersion"), logLevel: .debug))
    }
}

@main
struct VersionFloorExampleApp: App {
    init() { ExampleConfig.configure() }

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
