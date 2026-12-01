import Foundation

/// Resolved state of the app for the current version.
public enum DecisionStatus: String, Sendable, Codable, Equatable {
    case ok
    case softUpdate = "soft_update"
    case forceUpdate = "force_update"
    case maintenance
}

/// Where a decision came from.
public enum DecisionSource: String, Sendable, Codable, Equatable {
    case network
    case cache
    case staleCache = "stale_cache"
    case fallback
}

/// Texts and store link of a soft or force update. All texts come from the server.
public struct UpdateInfo: Sendable, Codable, Equatable {
    public let storeURL: URL
    public let latestVersion: String?
    public let title: String
    public let message: String
    public let primaryLabel: String?
    public let secondaryLabel: String?
    public let repromptAfterSeconds: Int?
}

public struct MaintenanceLink: Sendable, Codable, Equatable {
    public let label: String
    public let url: URL
}

/// Texts, optional end time and optional support link of a maintenance window.
public struct MaintenanceInfo: Sendable, Codable, Equatable {
    public let title: String
    public let message: String
    public let endsAt: Date?
    public let link: MaintenanceLink?
}

public struct Decision: Sendable, Equatable {
    public let status: DecisionStatus
    public let source: DecisionSource
    public let shouldPrompt: Bool
    public let update: UpdateInfo?
    public let maintenance: MaintenanceInfo?
    public let revision: Int?
    public let ruleId: String?
    public let fetchedAt: Date?

    /// `ok` with source `fallback`: the value before the first resolution and after any failure.
    public static let fallback = Decision(
        status: .ok, source: .fallback, shouldPrompt: false, update: nil,
        maintenance: nil, revision: nil, ruleId: nil, fetchedAt: nil)
}

/// Why a check failed. Delivered to `onError`, never thrown.
public enum VersionFloorError: Error, Sendable, Equatable {
    case notConfigured
    case invalidConfiguration(String)
    case network(String)
    case httpStatus(Int)
    case invalidResponse
    case storage(String)
    case urlRejected(String)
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
