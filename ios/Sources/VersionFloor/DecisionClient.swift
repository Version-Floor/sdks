import Foundation

let allowedURLSchemes: Set<String> = ["https", "itms-apps", "market"]
let maxBodyBytes = 65_536
let maxOsVersionLength = 32

/// Returns the URL when its scheme is allowed, otherwise nil. Hostile schemes never pass.
func safeURL(_ raw: String) -> URL? {
    guard let colon = raw.firstIndex(of: ":") else { return nil }
    let scheme = raw[raw.startIndex..<colon]
    guard let first = scheme.first, first.isASCII, first.isLetter,
        scheme.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "+-.".contains($0)) }),
        allowedURLSchemes.contains(scheme.lowercased()),
        let url = URL(string: raw), allowedURLSchemes.contains(url.scheme?.lowercased() ?? "")
    else { return nil }
    return url
}

enum ResponseParser {
    /// The validity rule of 06 section 4 plus the body size cap and the cache numbers.
    static func parse(_ body: Data) -> ParsedResponse? {
        guard !body.isEmpty, body.count <= maxBodyBytes,
            let doc = try? JSONDecoder().decode(JSONValue.self, from: body),
            let root = doc.object, let status = root["status"]?.string,
            let cache = root["cache"]?.object,
            let ttl = cache["ttl_seconds"]?.nonNegativeInt,
            let stale = cache["stale_if_error_seconds"]?.nonNegativeInt
        else { return nil }
        var parsed: (status: DecisionStatus, update: UpdateInfo?, maintenance: MaintenanceInfo?, reprompt: Int64) =
            (.ok, nil, nil, 0)
        switch status {
        case "soft_update", "force_update":
            guard let u = root["update"]?.object, let title = u["title"]?.string,
                let message = u["message"]?.string,
                let storeURL = u["store_url"]?.string.flatMap(safeURL)
            else { return nil }
            parsed.status = status == "soft_update" ? .softUpdate : .forceUpdate
            parsed.update = UpdateInfo(
                storeURL: storeURL, latestVersion: u["latest_version"]?.string,
                title: title, message: message, primaryLabel: u["primary_label"]?.string,
                secondaryLabel: u["secondary_label"]?.string,
                repromptAfterSeconds: u["reprompt_after_seconds"]?.nonNegativeInt.map { Int($0) })
            parsed.reprompt = (u["reprompt_after_seconds"]?.nonNegativeInt ?? 0) * 1000
        case "maintenance":
            guard let m = root["maintenance"]?.object, let title = m["title"]?.string,
                let message = m["message"]?.string
            else { return nil }
            parsed.status = .maintenance
            // A link with a disallowed scheme is dropped; the maintenance decision stays valid.
            var link: MaintenanceLink?
            if let l = m["link"]?.object, let label = l["label"]?.string,
                let url = l["url"]?.string.flatMap(safeURL)
            {
                link = MaintenanceLink(label: label, url: url)
            }
            parsed.maintenance = MaintenanceInfo(
                title: title, message: message,
                endsAt: m["ends_at"]?.string.flatMap(parseISODate), link: link)
        default:
            break
        }
        let known = parsed.status != .ok
        return ParsedResponse(
            status: parsed.status, revision: root["revision"]?.nonNegativeInt.map { Int($0) },
            ruleId: root["rule_id"]?.string, promptKey: known ? root["prompt_key"]?.string : nil,
            update: parsed.update, maintenance: parsed.maintenance, repromptAfterMs: parsed.reprompt,
            ttlMs: ttl * 1000, staleIfErrorMs: stale * 1000)
    }

    private static func parseISODate(_ s: String) -> Date? {
        let plain = ISO8601DateFormatter()
        if let d = plain.date(from: s) { return d }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: s)
    }
}

enum FetchResult: Sendable {
    case success(ParsedResponse)
    case failure(VersionFloorError)
}

struct DecisionClient: Sendable {
    let baseURL: URL
    let transport: any Transport
    let sdkHeader: String
    let timeout: TimeInterval
    let retryDelayNs: UInt64
    let sleep: @Sendable (UInt64) async -> Void

    init(
        baseURL: URL, transport: any Transport, sdkHeader: String, timeout: TimeInterval,
        retryDelayNs: UInt64 = 500_000_000,
        sleep: @escaping @Sendable (UInt64) async -> Void = { try? await Task.sleep(nanoseconds: $0) }
    ) {
        self.baseURL = baseURL
        self.transport = transport
        self.sdkHeader = sdkHeader
        self.timeout = timeout
        self.retryDelayNs = retryDelayNs
        self.sleep = sleep
    }

    func makeRequest(key: RequestKey, locale: String?, osVersion: String?) -> TransportRequest? {
        var query = [("platform", key.platform), ("version", key.version)]
        if let build = key.build { query.append(("build", build)) }
        if let locale { query.append(("locale", locale)) }
        if let osVersion { query.append(("os_version", osVersion)) }
        let base = baseURL.absoluteString.hasSuffix("/")
            ? String(baseURL.absoluteString.dropLast()) : baseURL.absoluteString
        let q = query.map { "\($0.0)=\(Self.encode($0.1))" }.joined(separator: "&")
        guard let url = URL(string: "\(base)/v1/apps/\(Self.encode(key.appKey))/decision?\(q)")
        else { return nil }
        return TransportRequest(url: url, headers: ["X-VersionFloor-SDK": sdkHeader], timeout: timeout)
    }

    /// One request, plus exactly one retry after 500 ms on network error, timeout or 5xx.
    func fetch(key: RequestKey, locale: String?, osVersion: String?) async -> FetchResult {
        guard let request = makeRequest(key: key, locale: locale, osVersion: osVersion) else {
            return .failure(.invalidConfiguration("request URL"))
        }
        var last: VersionFloorError = .invalidResponse
        for attempt in 0..<2 {
            if attempt == 1 { await sleep(retryDelayNs) }
            switch await transport.get(request) {
            case .response(let status, let body):
                if status == 200 {
                    guard let parsed = ResponseParser.parse(body) else { return .failure(.invalidResponse) }
                    return .success(parsed)
                }
                last = .httpStatus(status)
                if status < 500 { return .failure(last) }
            case .timeout:
                last = .network("timeout")
            case .networkError(let message):
                last = .network(message)
            }
        }
        return .failure(last)
    }

    /// Percent-encodes everything outside the unreserved set, so `+` and spaces are safe.
    static func encode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }
}

/// Real transport: ephemeral session, no URL cache, no cookies, one custom header.
/// The session is built on first use, so `configure` does no URLSession setup on the main thread.
final class URLSessionTransport: Transport, @unchecked Sendable {
    private let lock = NSLock()
    private var cached: URLSession?
    private let timeout: TimeInterval
    private let protocolClasses: [AnyClass]?

    init(timeout: TimeInterval, protocolClasses: [AnyClass]? = nil) {
        self.timeout = timeout
        self.protocolClasses = protocolClasses
    }

    private var session: URLSession {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        if let protocolClasses { config.protocolClasses = protocolClasses }
        let made = URLSession(configuration: config)
        cached = made
        return made
    }

    func get(_ request: TransportRequest) async -> TransportResult {
        var urlRequest = URLRequest(
            url: request.url, cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: request.timeout)
        urlRequest.httpMethod = "GET"
        urlRequest.httpShouldHandleCookies = false
        for (name, value) in request.headers { urlRequest.setValue(value, forHTTPHeaderField: name) }
        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else { return .networkError("not http") }
            return .response(status: http.statusCode, body: data)
        } catch let error as URLError where error.code == .timedOut {
            return .timeout
        } catch {
            return .networkError(String(describing: (error as? URLError)?.code.rawValue ?? -1))
        }
    }
}
