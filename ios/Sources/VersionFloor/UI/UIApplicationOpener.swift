#if canImport(UIKit)
import UIKit

/// Opens URLs with `UIApplication`. The scheme allowlist is applied by the core before this runs.
struct UIApplicationOpener: URLOpening {
    @MainActor func open(_ url: URL) async -> Bool {
        await UIApplication.shared.open(url, options: [:])
    }
}
#endif
