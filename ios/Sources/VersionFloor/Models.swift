import Foundation

/// Resolved state of the app for the current version.
public enum DecisionStatus: String, Sendable, Codable, Equatable {
    /// No action needed.
    case ok
    /// A newer version is available and the update is optional.
    case softUpdate = "soft_update"
    /// This version is blocked until the app is updated.
    case forceUpdate = "force_update"
    /// The app is in a maintenance window.
    case maintenance
}

/// Where a decision came from.
public enum DecisionSource: String, Sendable, Codable, Equatable {
    /// A fresh response from the decision API.
    case network
    /// A cached response that is still within its time to live.
    case cache
    /// An expired cached response used because the check failed and the cached decision still blocks.
    case staleCache = "stale_cache"
    /// No usable response; the app is treated as `ok`.
    case fallback
}

/// Texts and store link of a soft or force update. All texts come from the server.
public struct UpdateInfo: Sendable, Codable, Equatable {
    /// App Store URL opened by `openStore()`.
    public let storeURL: URL
    /// Latest published version, when the server sends it.
    public let latestVersion: String?
    /// Screen title, as sent by the server.
    public let title: String
    /// Screen message, as sent by the server.
    public let message: String
    /// Label of the primary button, when the server sends one.
    public let primaryLabel: String?
    /// Label of the secondary (dismiss) button of a soft update.
    public let secondaryLabel: String?
    /// Seconds before a dismissed soft update shows again.
    public let repromptAfterSeconds: Int?
}

/// A support or status link shown on the maintenance screen.
public struct MaintenanceLink: Sendable, Codable, Equatable {
    /// Link text.
    public let label: String
    /// Link target. Only allowed schemes are opened.
    public let url: URL
}

/// Texts, optional end time and optional support link of a maintenance window.
public struct MaintenanceInfo: Sendable, Codable, Equatable {
    /// Screen title, as sent by the server.
    public let title: String
    /// Screen message, as sent by the server.
    public let message: String
    /// Expected end of the maintenance window.
    public let endsAt: Date?
    /// Optional support link.
    public let link: MaintenanceLink?
}

/// The resolved state the app should present. Read it from `VersionFloor.decision`.
public struct Decision: Sendable, Equatable {
    /// What the app should do.
    public let status: DecisionStatus
    /// Where this decision came from.
    public let source: DecisionSource
    /// Whether a soft update card should be shown now.
    public let shouldPrompt: Bool
    /// Update texts and store link, for update statuses.
    public let update: UpdateInfo?
    /// Maintenance texts, for the maintenance status.
    public let maintenance: MaintenanceInfo?
    /// Revision of the published configuration, when sent.
    public let revision: Int?
    /// Identifier of the matching rule, when sent.
    public let ruleId: String?
    /// When the underlying response was fetched.
    public let fetchedAt: Date?

    /// `ok` with source `fallback`: the value before the first resolution and after any failure.
    public static let fallback = Decision(
        status: .ok, source: .fallback, shouldPrompt: false, update: nil,
        maintenance: nil, revision: nil, ruleId: nil, fetchedAt: nil)
}

/// Why a check failed. Delivered to `onError`, never thrown.
public enum VersionFloorError: Error, Sendable, Equatable {
    /// `configure` was not called.
    case notConfigured
    /// The app key or options are invalid.
    case invalidConfiguration(String)
    /// The request failed or timed out.
    case network(String)
    /// The server answered with an unexpected HTTP status.
    case httpStatus(Int)
    /// The response body did not match the contract.
    case invalidResponse
    /// The cache record could not be read or written.
    case storage(String)
    /// A URL was refused because its scheme is not allowed.
    case urlRejected(String)
    /// The system could not open the URL.
    case urlOpenFailed
}

/// A parsed 200 response, also the shape persisted in the cache record.
struct ParsedResponse: Sendable, Codable, Equatable {
    var status: DecisionStatus
    var revision: Int?
    var ruleId: String?
    var promptKey: String?
    var update: UpdateInfo?
    var maintenance: MaintenanceInfo?
    var repromptAfterMs: Int64
    var ttlMs: Int64
    var staleIfErrorMs: Int64
}

struct RequestKey: Sendable, Codable, Equatable {
    var appKey: String
    var platform: String
    var version: String
    var build: String?
}

/// The persisted record: one per app key. `response` is nil after a blocking cache was cleared.
struct CacheRecord: Sendable, Codable, Equatable {
    var requestKey: RequestKey
    var response: ParsedResponse?
    var fetchedAt: Int64
    var dismissals: [String: Int64]
}

/// Loose JSON value used to parse responses without trusting their shape.
enum JSONValue: Decodable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let v = try? c.decode(Bool.self) {
            self = .bool(v)
        } else if let v = try? c.decode(Double.self) {
            self = .number(v)
        } else if let v = try? c.decode(String.self) {
            self = .string(v)
        } else if let v = try? c.decode([JSONValue].self) {
            self = .array(v)
        } else {
            self = .object(try c.decode([String: JSONValue].self))
        }
    }

    var string: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    var object: [String: JSONValue]? {
        if case .object(let o) = self { return o }
        return nil
    }

    /// A JSON number that is a whole number >= 0, clamped so later arithmetic cannot overflow.
    var nonNegativeInt: Int64? {
        guard case .number(let d) = self, d >= 0, d == d.rounded(.towardZero) else { return nil }
        return Int64(min(d, 1e12))
    }
}
