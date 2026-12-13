import Foundation

/// Values read from the app and the OS. Read lazily, off the main thread.
struct DetectedEnvironment: Sendable {
    var version: String?
    var build: String?
    var locale: String?
    var osVersion: String?
}

/// `major.minor`, plus `.patch` when it is not 0 (for example `17.4`, `17.4.1`).
func formatOSVersion(major: Int, minor: Int, patch: Int) -> String {
    patch == 0 ? "\(major).\(minor)" : "\(major).\(minor).\(patch)"
}

private func clean(_ value: String?, limit: Int? = nil) -> String? {
    var text = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if let limit { text = String(text.prefix(limit)) }
    return text.isEmpty ? nil : text
}

/// A decision with the `cache.ttl_seconds` of the response behind it.
private final class Decided {
    let decision: Decision
    let ttl: TimeInterval?

    init(decision: Decision, ttl: TimeInterval?) {
        self.decision = decision
        self.ttl = ttl
    }
}

/// Resolves the decision from the server response. No version comparison happens here.
actor StateMachine {
    typealias Publish = @Sendable @MainActor (Decision) -> Void

    private let appKey: String
    private let platform: String
    private let enabled: Bool
    private let detect: @Sendable () -> DetectedEnvironment
    private let clock: any Clock
    private let store: CacheStore
    private let client: DecisionClient
    private let reporter: ErrorReporter
    private let publish: Publish

    private var env: DetectedEnvironment?
    private var inFlight: Task<Decision, Never>?
    private var inFlightID = 0
    private var inFlightForced = false
    private var generation = 0
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private(set) var last: Decision = .fallback
    /// `cache.ttl_seconds` of the last response behind a decision.
    private(set) var cacheTTL: TimeInterval?

    init(
        appKey: String, platform: String = "ios", enabled: Bool,
        detect: @escaping @Sendable () -> DetectedEnvironment, clock: any Clock,
        store: CacheStore, client: DecisionClient, reporter: ErrorReporter,
        publish: @escaping Publish
    ) {
        self.appKey = appKey
        self.platform = platform
        self.enabled = enabled
        self.detect = detect
        self.clock = clock
        self.store = store
        self.client = client
        self.reporter = reporter
        self.publish = publish
    }

    /// Concurrent calls share one resolution. A forced call joining a check answered
    /// from cache (no request) runs its own forced check.
    func check(force: Bool = false) async -> Decision {
        if let running = inFlight {
            if !force || inFlightForced { return await running.value }
            let gen = generation
            let joined = await running.value
            if joined.source == .cache && gen == generation { return await check(force: true) }
            return joined
        }
        inFlightForced = force
        inFlightID += 1
        let id = inFlightID
        let task = Task { () -> Decision in
            let decision = await self.resolve(force: force)
            if self.inFlightID == id { self.inFlight = nil }
            return decision
        }
        inFlight = task
        return await task.value
    }

    /// Replaces the version and build of the request key, then the caller checks again.
    func changeVersion(_ version: String, build: String?) {
        var current = env ?? detect()
        current.version = version
        current.build = build
        env = current
    }

    /// Records a dismissal for the current soft update and re-emits it with `shouldPrompt` recomputed.
    func dismissSoftUpdate() async -> Decision {
        guard enabled, last.status == .softUpdate, let key = requestKey() else { return last }
        let gen = generation
        let source = last.source
        let decided: Decided? = await locked {
            let now = clock.nowMs()
            guard gen == generation, let record = await load(now: now), record.requestKey == key,
                let response = record.response, response.status == .softUpdate
            else { return nil }
            var dismissals = record.dismissals
            dismissals[response.promptKey ?? ""] = now
            let updated = record.with(dismissals: dismissals)
            await store.save(updated)
            return decide(updated, source: source, now: now)
        }
        guard let decided else { return last }
        return await emit(decided.decision, ttl: decided.ttl, gen: gen)
    }

    /// Deletes the persisted record and returns to `ok` / `fallback`. Starts no request.
    func reset() async -> Decision {
        generation += 1
        inFlight = nil
        let gen = generation
        await locked { await store.clear() }
        return await emit(.fallback, gen: gen)
    }

    /// Runs `body` with no other locked section in progress, in call order.
    private func locked<T>(_ body: () async -> T) async -> T {
        if busy {
            await withCheckedContinuation { waiters.append($0) }
        } else {
            busy = true
        }
        let result = await body()
        if waiters.isEmpty { busy = false } else { waiters.removeFirst().resume() }
        return result
    }

    private func requestKey() -> RequestKey? {
        let current = env ?? detect()
        env = current
        guard let version = clean(current.version) else { return nil }
        return RequestKey(appKey: appKey, platform: platform, version: version, build: clean(current.build))
    }

    /// Drops the value when a reset happened since `gen` was read.
    private func emit(_ decision: Decision, ttl: TimeInterval? = nil, gen: Int) async -> Decision {
        guard gen == generation else { return last }
        last = decision
        cacheTTL = ttl
        await publish(decision)
        return decision
    }

    private func resolve(force: Bool) async -> Decision {
        let gen = generation
        guard enabled else { return await emit(.fallback, gen: gen) }
        guard let key = requestKey() else {
            await reporter.report(.invalidConfiguration("app version unavailable"))
            return await emit(.fallback, gen: gen)
        }
        let now = clock.nowMs()
        let record: CacheRecord? = await locked {
            guard let found = await load(now: now) else { return nil }
            if found.requestKey == key { return found }
            await store.clear()
            return nil
        }
        let rolledBack = record.map { now < $0.fetchedAt } ?? false
        if let found = record, let response = found.response, !rolledBack, !force,
            now - found.fetchedAt < response.ttlMs
        {
            let decided = decide(found, source: .cache, now: now)
            return await emit(decided.decision, ttl: decided.ttl, gen: gen)
        }
        let result = await client.fetch(
            key: key, locale: clean(env?.locale), osVersion: clean(env?.osVersion, limit: maxOsVersionLength))
        switch result {
        case .success(let response):
            let decided: Decided? = await locked {
                guard gen == generation else { return nil }
                // Reload so a dismissal recorded while the request ran is kept.
                let latest = await load(now: now)
                let dismissals = latest?.requestKey == key ? latest?.dismissals ?? [:] : [:]
                let next = CacheRecord(requestKey: key, response: response, fetchedAt: now, dismissals: dismissals)
                await store.save(next)
                return decide(next, source: .network, now: now)
            }
            guard let decided else { return last }
            return await emit(decided.decision, ttl: decided.ttl, gen: gen)
        case .failure(let error):
            guard gen == generation else { return last }
            await reporter.report(error)
            let decided = await locked { gen == generation ? await failOpen(record, now: now) : nil }
            guard let decided else { return last }
            return await emit(decided.decision, ttl: decided.ttl, gen: gen)
        }
    }

    /// Stale blocking cache inside its window, otherwise clear it (keeping dismissals) and fail open.
    /// A non-blocking cached response is left in place, as in the Flutter SDK and the reference.
    private func failOpen(_ record: CacheRecord?, now: Int64) async -> Decided {
        guard let found = record, let response = found.response,
            response.status == .forceUpdate || response.status == .maintenance
        else { return Decided(decision: .fallback, ttl: nil) }
        if now >= found.fetchedAt, now - found.fetchedAt < response.ttlMs + response.staleIfErrorMs {
            return decide(found, source: .staleCache, now: now)
        }
        if found.dismissals.isEmpty {
            await store.clear()
        } else {
            await store.save(
                CacheRecord(
                    requestKey: found.requestKey, response: nil, fetchedAt: found.fetchedAt,
                    dismissals: found.dismissals))
        }
        return Decided(decision: .fallback, ttl: nil)
    }

    /// Loads the record and drops dismissals dated after `now` (clock moved back).
    private func load(now: Int64) async -> CacheRecord? {
        guard let record = await store.load() else { return nil }
        let kept = record.dismissals.filter { $0.value <= now }
        if kept.count == record.dismissals.count { return record }
        let pruned = record.with(dismissals: kept)
        await store.save(pruned)
        return pruned
    }

    private func decide(_ record: CacheRecord, source: DecisionSource, now: Int64) -> Decided {
        guard let response = record.response else { return Decided(decision: .fallback, ttl: nil) }
        var shouldPrompt = response.status != .ok
        if response.status == .softUpdate, let at = record.dismissals[response.promptKey ?? ""] {
            shouldPrompt = now - at >= response.repromptAfterMs
        }
        let decision = Decision(
            status: response.status, source: source, shouldPrompt: shouldPrompt,
            update: response.update, maintenance: response.maintenance,
            revision: response.revision, ruleId: response.ruleId,
            fetchedAt: Date(timeIntervalSince1970: Double(record.fetchedAt) / 1000))
        return Decided(decision: decision, ttl: TimeInterval(response.ttlMs) / 1000)
    }
}
