import Foundation
import Testing

@testable import VersionFloor

struct ScenarioError: Error, CustomStringConvertible {
    let description: String
}

struct Scenario: Decodable {
    struct Key: Decodable {
        let app_key: String
        let platform: String
        let version: String
        let build: String?
    }

    enum Event: Decodable {
        case check(force: Bool)
        case foreground
        case dismissSoft
        case versionChanged(version: String, build: String?)
        case clockSet

        private enum Keys: String, CodingKey { case type, force, version, build }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            switch try c.decode(String.self, forKey: .type) {
            case "check": self = .check(force: try c.decodeIfPresent(Bool.self, forKey: .force) ?? false)
            case "foreground": self = .foreground
            case "dismiss_soft": self = .dismissSoft
            case "version_changed":
                self = .versionChanged(
                    version: try c.decode(String.self, forKey: .version),
                    build: try c.decodeIfPresent(String.self, forKey: .build))
            case "clock_set": self = .clockSet
            case let other: throw ScenarioError(description: "unknown event type \(other)")
            }
        }
    }

    enum Outcome: Decodable {
        case response(fixture: String, status: Int)
        case http(status: Int)
        case timeout
        case networkError

        private enum Keys: String, CodingKey { case type, fixture, status }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            switch try c.decode(String.self, forKey: .type) {
            case "response":
                self = .response(
                    fixture: try c.decode(String.self, forKey: .fixture),
                    status: try c.decode(Int.self, forKey: .status))
            case "http": self = .http(status: try c.decode(Int.self, forKey: .status))
            case "timeout": self = .timeout
            case "network_error": self = .networkError
            case let other: throw ScenarioError(description: "unknown outcome type \(other)")
            }
        }
    }

    struct Expect: Decodable {
        let status: String
        let source: String
        let shouldPrompt: Bool
    }

    struct Step: Decodable {
        let at_ms: Int64
        let event: Event
        let network: [Outcome]?
        let expect: Expect?
    }

    let id: String
    let request_key: Key
    let os_version: String
    let steps: [Step]
}

/// Wire spelling to the SDK's enums, spelled out on purpose.
let statusMap: [String: DecisionStatus] = [
    "ok": .ok, "soft_update": .softUpdate, "force_update": .forceUpdate, "maintenance": .maintenance,
]
let sourceMap: [String: DecisionSource] = [
    "network": .network, "cache": .cache, "stale_cache": .staleCache, "fallback": .fallback,
]

/// Serves scripted outcomes and checks every request against the scenario.
final class ScriptedTransport: Transport, @unchecked Sendable {
    private let lock = NSLock()
    private var queue: [Scenario.Outcome] = []
    private var key: Scenario.Key
    private let osVersion: String
    private(set) var problems: [String] = []
    private(set) var lastFixture: String?

    init(key: Scenario.Key, osVersion: String) {
        self.key = key
        self.osVersion = osVersion
    }

    func load(_ outcomes: [Scenario.Outcome]) {
        lock.lock()
        queue = outcomes
        lastFixture = nil
        lock.unlock()
    }

    func setKey(version: String, build: String?) {
        lock.lock()
        key = Scenario.Key(app_key: key.app_key, platform: key.platform, version: version, build: build)
        lock.unlock()
    }

    var unconsumed: Int {
        lock.lock()
        defer { lock.unlock() }
        return queue.count
    }

    func get(_ request: TransportRequest) async -> TransportResult {
        lock.withLock { serve(request) }
    }

    private func serve(_ request: TransportRequest) -> TransportResult {
        let q = query(request)
        var expected = ["platform": key.platform, "version": key.version, "os_version": osVersion]
        if let build = key.build { expected["build"] = build }
        if q != expected { problems.append("query \(q) != \(expected)") }
        if request.url.path != "/v1/apps/\(key.app_key)/decision" { problems.append("path \(request.url.path)") }
        if request.headers.count != 1 || request.headers["X-VersionFloor-SDK"] == nil {
            problems.append("headers \(request.headers)")
        }
        guard !queue.isEmpty else {
            problems.append("transport called without a scripted outcome")
            return .networkError("unscripted")
        }
        switch queue.removeFirst() {
        case .response(let fixture, let status):
            lastFixture = fixture
            let body = (try? fixtureData(fixture)) ?? Data()
            return .response(status: status, body: body)
        case .http(let status): return .response(status: status, body: Data())
        case .timeout: return .timeout
        case .networkError: return .networkError("scripted")
        }
    }
}

func scenarioFiles() -> [URL] {
    let dir = contractDirectory.appendingPathComponent("scenarios")
    let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
    return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
}

func runScenario(at file: URL) async throws {
    let scenario = try JSONDecoder().decode(Scenario.self, from: Data(contentsOf: file))
    let name = file.deletingPathExtension().lastPathComponent
    #expect(scenario.id == name)
    let clock = ManualClock()
    let transport = ScriptedTransport(key: scenario.request_key, osVersion: scenario.os_version)
    let reporter = ErrorReporter.none
    let key = scenario.request_key
    let machine = StateMachine(
        appKey: key.app_key, platform: key.platform, enabled: true,
        detect: {
            DetectedEnvironment(version: key.version, build: key.build, locale: nil, osVersion: scenario.os_version)
        },
        clock: clock, store: CacheStore(storage: MemoryStorage(), reporter: reporter),
        client: DecisionClient(
            baseURL: URL(string: "https://check.example.test")!, transport: transport,
            sdkHeader: "ios/test", timeout: 5, sleep: { _ in }),
        reporter: reporter, publish: { _ in })

    for (index, step) in scenario.steps.enumerated() {
        let label = "\(name) step \(index)"
        clock.set(step.at_ms)
        let decision: Decision
        switch step.event {
        case .clockSet: continue
        case .check(let force):
            transport.load(step.network ?? [])
            decision = await machine.check(force: force)
        case .foreground:
            transport.load(step.network ?? [])
            decision = await machine.check(force: false)
        case .dismissSoft:
            transport.load(step.network ?? [])
            decision = await machine.dismissSoftUpdate()
        case .versionChanged(let version, let build):
            transport.setKey(version: version, build: build)
            await machine.changeVersion(version, build: build)
            transport.load(step.network ?? [])
            decision = await machine.check(force: false)
        }
        let expect = try #require(step.expect, Comment(rawValue: label))
        #expect(decision.status == statusMap[expect.status], Comment(rawValue: "\(label) status"))
        #expect(decision.source == sourceMap[expect.source], Comment(rawValue: "\(label) source"))
        #expect(decision.shouldPrompt == expect.shouldPrompt, Comment(rawValue: "\(label) shouldPrompt"))
        #expect(transport.unconsumed == 0, Comment(rawValue: "\(label) left outcomes unconsumed"))
        #expect(transport.problems.isEmpty, Comment(rawValue: "\(label) \(transport.problems)"))
        if decision.source == .network, decision.status != .ok, let fixture = transport.lastFixture {
            let doc = try JSONSerialization.jsonObject(with: fixtureData(fixture)) as? [String: Any]
            let section = (doc?["update"] as? [String: Any]) ?? (doc?["maintenance"] as? [String: Any])
            let title = decision.update?.title ?? decision.maintenance?.title
            let message = decision.update?.message ?? decision.maintenance?.message
            #expect(title == section?["title"] as? String, Comment(rawValue: "\(label) title verbatim"))
            #expect(message == section?["message"] as? String, Comment(rawValue: "\(label) message verbatim"))
        }
    }
}

@Suite struct ScenarioRunnerTests {
    @Test func scenarioDirectoryIsNotEmpty() {
        #expect(scenarioFiles().count >= 55)
    }

    @Test(arguments: scenarioFiles())
    func scenario(file: URL) async throws {
        try await runScenario(at: file)
    }

    @Test func unknownEventTypeFails() {
        let json = Data(#"{"type":"teleport"}"#.utf8)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(Scenario.Event.self, from: json) }
    }

    @Test func unknownOutcomeTypeFails() {
        let json = Data(#"{"type":"dns_failure"}"#.utf8)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(Scenario.Outcome.self, from: json) }
    }
}
