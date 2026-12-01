import Foundation
import Testing

@testable import VersionFloor

final class SleepLog: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [UInt64] = []

    func add(_ ns: UInt64) {
        lock.lock()
        values.append(ns)
        lock.unlock()
    }

    var all: [UInt64] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}

private let key = RequestKey(appKey: testAppKey, platform: "ios", version: "1.0.0", build: "100")

private func makeClient(_ transport: any Transport, sleeps: SleepLog = SleepLog()) -> DecisionClient {
    DecisionClient(
        baseURL: URL(string: "https://check.example.test")!, transport: transport,
        sdkHeader: "ios/test", timeout: 5, sleep: { sleeps.add($0) })
}

@Suite struct DecisionClientTests {
    @Test func requestHasOnlyDocumentedPathQueryAndHeader() async throws {
        let transport = QueueTransport([try okBody("ok.json")])
        _ = await makeClient(transport).fetch(key: key, locale: "tr-TR", osVersion: "17.4")
        let request = try #require(transport.requests.first)
        #expect(request.url.path == "/v1/apps/\(testAppKey)/decision")
        #expect(request.url.host == "check.example.test")
        #expect(query(request) == ["platform": "ios", "version": "1.0.0", "build": "100", "locale": "tr-TR", "os_version": "17.4"])
        #expect(request.headers == ["X-VersionFloor-SDK": "ios/test"])
        #expect(request.timeout == 5)
    }

    @Test func queryValuesArePercentEncoded() throws {
        let raw = RequestKey(appKey: testAppKey, platform: "ios", version: "1.0+beta 2", build: nil)
        let request = try #require(makeClient(QueueTransport()).makeRequest(key: raw, locale: nil, osVersion: "a&b=c"))
        #expect(request.url.query == "platform=ios&version=1.0%2Bbeta%202&os_version=a%26b%3Dc")
    }

    @Test(arguments: [
        TransportResult.response(status: 500, body: Data()), .response(status: 503, body: Data()),
        .networkError("x"), .timeout,
    ])
    func retriesExactlyOnceAfter500ms(first: TransportResult) async throws {
        let sleeps = SleepLog()
        let transport = QueueTransport([first, first])
        let result = await makeClient(transport, sleeps: sleeps).fetch(key: key, locale: nil, osVersion: nil)
        guard case .failure = result else { Issue.record("expected failure"); return }
        #expect(transport.requests.count == 2)
        #expect(sleeps.all == [500_000_000])
        let ok = QueueTransport([first, try okBody("ok.json")])
        guard case .success = await makeClient(ok).fetch(key: key, locale: nil, osVersion: nil) else {
            Issue.record("expected success after retry"); return
        }
        #expect(ok.requests.count == 2)
    }

    @Test(arguments: [400, 404, 429, 304])
    func neverRetriesOn4xx(status: Int) async {
        let sleeps = SleepLog()
        let transport = QueueTransport([.response(status: status, body: Data()), .response(status: 200, body: Data())])
        let result = await makeClient(transport, sleeps: sleeps).fetch(key: key, locale: nil, osVersion: nil)
        guard case .failure(.httpStatus(let s)) = result else { Issue.record("expected httpStatus"); return }
        #expect(s == status)
        #expect(transport.requests.count == 1)
        #expect(sleeps.all.isEmpty)
    }

    @Test func invalidBodyIsAFailureWithoutRetry() async {
        let transport = QueueTransport([.response(status: 200, body: Data("nope".utf8))])
        let result = await makeClient(transport).fetch(key: key, locale: nil, osVersion: nil)
        guard case .failure(.invalidResponse) = result else { Issue.record("expected invalidResponse"); return }
        #expect(transport.requests.count == 1)
    }
}

/// Answers requests of `URLSessionTransport` from a script, and records what it saw.
final class StubProtocol: URLProtocol, @unchecked Sendable {
    enum Reply: Sendable {
        case http(Int, Data)
        case fail(URLError.Code)
    }

    nonisolated(unsafe) static var replies: [Reply] = []
    nonisolated(unsafe) static var seen: [URLRequest] = []
    static let lock = NSLock()

    static func reset(_ replies: [Reply]) {
        lock.withLock {
            self.replies = replies
            seen = []
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let reply: Reply = Self.lock.withLock {
            Self.seen.append(request)
            return Self.replies.isEmpty ? .fail(.cannotConnectToHost) : Self.replies.removeFirst()
        }
        switch reply {
        case .http(let status, let body):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .allowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        case .fail(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        }
    }

    override func stopLoading() {}
}

@Suite(.serialized) struct URLSessionTransportTests {
    private func transport() -> URLSessionTransport {
        URLSessionTransport(timeout: 2.5, protocolClasses: [StubProtocol.self])
    }

    private func request() -> TransportRequest {
        TransportRequest(
            url: URL(string: "https://check.example.test/v1/apps/\(testAppKey)/decision?platform=ios&version=1")!,
            headers: ["X-VersionFloor-SDK": "ios/test"], timeout: 2.5)
    }

    @Test func sendsOneCustomHeaderNoCacheNoCookies() async throws {
        StubProtocol.reset([.http(200, Data("{}".utf8))])
        let result = await transport().get(request())
        #expect(result == .response(status: 200, body: Data("{}".utf8)))
        let seen = try #require(StubProtocol.lock.withLock { StubProtocol.seen.first })
        #expect(seen.cachePolicy == .reloadIgnoringLocalCacheData)
        #expect(seen.httpShouldHandleCookies == false)
        #expect(seen.timeoutInterval == 2.5)
        #expect(seen.httpMethod == "GET")
        let custom = (seen.allHTTPHeaderFields ?? [:]).keys.filter { $0.lowercased().hasPrefix("x-") }
        #expect(custom == ["X-VersionFloor-SDK"])
        #expect(seen.value(forHTTPHeaderField: "Cookie") == nil)
        #expect(seen.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func mapsTimeoutAndNetworkErrors() async {
        StubProtocol.reset([.fail(.timedOut), .fail(.notConnectedToInternet), .http(503, Data())])
        let t = transport()
        #expect(await t.get(request()) == .timeout)
        guard case .networkError = await t.get(request()) else { Issue.record("expected networkError"); return }
        #expect(await t.get(request()) == .response(status: 503, body: Data()))
    }

    @Test func retryAfterRealDelayThenSuccess() async throws {
        let body = try fixtureData("ok.json")
        StubProtocol.reset([.http(500, Data()), .http(200, body)])
        let client = DecisionClient(
            baseURL: URL(string: "https://check.example.test")!, transport: transport(),
            sdkHeader: "ios/test", timeout: 2.5)
        let started = Date()
        let result = await client.fetch(key: key, locale: nil, osVersion: "17.4")
        let elapsed = Date().timeIntervalSince(started)
        guard case .success(let parsed) = result else { Issue.record("expected success"); return }
        #expect(parsed.status == .ok)
        #expect(StubProtocol.lock.withLock { StubProtocol.seen.count } == 2)
        #expect(elapsed >= 0.45 && elapsed < 3)
    }

    @Test func noRetryOn404() async {
        StubProtocol.reset([.http(404, Data()), .http(200, Data())])
        let client = DecisionClient(
            baseURL: URL(string: "https://check.example.test")!, transport: transport(),
            sdkHeader: "ios/test", timeout: 2.5)
        let result = await client.fetch(key: key, locale: nil, osVersion: nil)
        guard case .failure(.httpStatus(404)) = result else { Issue.record("expected 404"); return }
        #expect(StubProtocol.lock.withLock { StubProtocol.seen.count } == 1)
    }
}
