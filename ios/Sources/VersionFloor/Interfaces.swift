import Foundation

/// Wall clock in epoch milliseconds, injectable for tests.
protocol Clock: Sendable {
    func nowMs() -> Int64
}

struct SystemClock: Clock {
    func nowMs() -> Int64 { Int64((Date().timeIntervalSince1970 * 1000).rounded(.down)) }
}

struct TransportRequest: Sendable, Equatable {
    let url: URL
    let headers: [String: String]
    let timeout: TimeInterval
}

enum TransportResult: Sendable, Equatable {
    case response(status: Int, body: Data)
    case timeout
    case networkError(String)
}

protocol Transport: Sendable {
    func get(_ request: TransportRequest) async -> TransportResult
}

/// Persists one blob per app key. Called only from the cache actor, off the main thread.
protocol Storage: Sendable {
    func load() throws -> Data?
    func save(_ data: Data) throws
    func clear() throws
}

/// Opens a URL for the user. The UIKit implementation is `UIApplicationOpener`.
protocol URLOpening: Sendable {
    @MainActor func open(_ url: URL) async -> Bool
}

/// Used until a UI layer provides a real opener: reports failure instead of opening anything.
struct UnavailableURLOpener: URLOpening {
    @MainActor func open(_ url: URL) async -> Bool { false }
}

/// The opener a configured SDK uses by default: `UIApplication` on iOS, a refusing stub elsewhere.
func makeDefaultOpener() -> any URLOpening {
    #if canImport(UIKit)
    UIApplicationOpener()
    #else
    UnavailableURLOpener()
    #endif
}
