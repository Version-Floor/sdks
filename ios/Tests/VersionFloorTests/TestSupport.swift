import Foundation
import Testing

@testable import VersionFloor

let contractDirectory: URL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("contract", isDirectory: true)

func fixtureData(_ name: String) throws -> Data {
    try Data(contentsOf: contractDirectory.appendingPathComponent("fixtures/responses/\(name)"))
}

let testAppKey = "vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2"

final class ManualClock: Clock, @unchecked Sendable {
    private let lock = NSLock()
    private var value: Int64 = 0

    func nowMs() -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func set(_ ms: Int64) {
        lock.lock()
        value = ms
        lock.unlock()
    }
}

final class MemoryStorage: Storage, @unchecked Sendable {
    private let lock = NSLock()
    private var blob: Data?
    private(set) var calls = 0

    func load() throws -> Data? {
        lock.lock()
        defer { lock.unlock() }
        calls += 1
        return blob
    }

    func save(_ data: Data) throws {
        lock.lock()
        defer { lock.unlock() }
        calls += 1
        blob = data
    }

    func clear() throws {
        lock.lock()
        defer { lock.unlock() }
        calls += 1
        blob = nil
    }

    var current: Data? {
        lock.lock()
        defer { lock.unlock() }
        return blob
    }
}

/// Serves a queue of outcomes and records every request it sees.
final class QueueTransport: Transport, @unchecked Sendable {
    private let lock = NSLock()
    private var queue: [TransportResult]
    private(set) var requests: [TransportRequest] = []
    var gate: (@Sendable () async -> Void)?

    init(_ outcomes: [TransportResult] = []) { queue = outcomes }

    func push(_ outcomes: [TransportResult]) {
        lock.lock()
        queue.append(contentsOf: outcomes)
        lock.unlock()
    }

    var remaining: Int {
        lock.lock()
        defer { lock.unlock() }
        return queue.count
    }

    func get(_ request: TransportRequest) async -> TransportResult {
        if let gate { await gate() }
        return lock.withLock {
            requests.append(request)
            return queue.isEmpty ? .networkError("unscripted") : queue.removeFirst()
        }
    }
}

func query(_ request: TransportRequest) -> [String: String] {
    let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
}

func okBody(_ name: String) throws -> TransportResult {
    .response(status: 200, body: try fixtureData(name))
}

/// A machine wired to in-memory parts, for tests that do not need the scenario runner.
struct Harness {
    let clock = ManualClock()
    let storage = MemoryStorage()
    let transport: QueueTransport
    let machine: StateMachine
    let store: CacheStore
    let errors = ErrorLog()
    let published = Collector<Decision>()

    init(
        _ outcomes: [TransportResult] = [], version: String = "1.0.0", build: String? = "100",
        osVersion: String = "17.4", storage shared: MemoryStorage? = nil, platform: String = "ios",
        storageOverride: (any Storage)? = nil
    ) {
        let storage: any Storage = storageOverride ?? shared ?? self.storage
        transport = QueueTransport(outcomes)
        let log = errors
        let reporter = ErrorReporter { log.add($0) }
        store = CacheStore(storage: storage, reporter: reporter)
        machine = StateMachine(
            appKey: testAppKey, platform: platform, enabled: true,
            detect: { DetectedEnvironment(version: version, build: build, locale: nil, osVersion: osVersion) },
            clock: clock, store: store,
            client: DecisionClient(
                baseURL: URL(string: "https://check.example.test")!, transport: transport,
                sdkHeader: "ios/test", timeout: 5, sleep: { _ in }),
            reporter: reporter, publish: { [published] in published.add($0) })
    }
}

final class ErrorLog: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [VersionFloorError] = []

    func add(_ error: VersionFloorError) {
        lock.lock()
        items.append(error)
        lock.unlock()
    }

    var all: [VersionFloorError] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }
}

/// Wraps a storage and can hold one `load` until the test releases it.
final class BlockingStorage: Storage, @unchecked Sendable {
    let inner = MemoryStorage()
    private let lock = NSLock()
    private let semaphore = DispatchSemaphore(value: 0)
    private var loads = 0
    private var blockAt: Int?
    private var entered = false
    private var saves = 0
    private var blockSaveAt: Int?

    /// Blocks the `n`th `save` from now on (1 is the next one); `release()` frees it.
    func blockSave(number n: Int) {
        lock.withLock {
            saves = 0
            blockSaveAt = n
            entered = false
        }
    }

    /// Blocks the `n`th `load` from now on (1 is the next one).
    func blockLoad(number n: Int) {
        lock.withLock {
            loads = 0
            blockAt = n
            entered = false
        }
    }

    var isBlocked: Bool { lock.withLock { entered } }
    func release() { semaphore.signal() }

    func load() throws -> Data? {
        let shouldBlock: Bool = lock.withLock {
            loads += 1
            if loads == blockAt { entered = true; return true }
            return false
        }
        if shouldBlock { semaphore.wait() }
        return try inner.load()
    }

    func save(_ data: Data) throws {
        let shouldBlock: Bool = lock.withLock {
            saves += 1
            if saves == blockSaveAt { entered = true; return true }
            return false
        }
        if shouldBlock { semaphore.wait() }
        try inner.save(data)
    }

    func clear() throws { try inner.clear() }
}

/// Holds transport calls until opened and counts how many arrived.
actor Latch {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private(set) var entered = 0

    func wait() async {
        entered += 1
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

func eventually(_ condition: @Sendable () async -> Bool) async -> Bool {
    for _ in 0..<300 {
        if await condition() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return false
}
