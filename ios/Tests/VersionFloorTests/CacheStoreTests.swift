import Foundation
import Testing

@testable import VersionFloor

private func tempDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("vf-test-\(UUID().uuidString)", isDirectory: true)
}

private let sampleKey = RequestKey(appKey: testAppKey, platform: "ios", version: "1.0.0", build: "100")

@Suite struct CacheStoreTests {
    private func record() throws -> CacheRecord {
        let response = try #require(ResponseParser.parse(try fixtureData("force_update.json")))
        return CacheRecord(requestKey: sampleKey, response: response, fetchedAt: 1_800_000_000_000, dismissals: ["a": 5])
    }

    @Test func roundTripsThroughAFileInTheGivenDirectory() async throws {
        let dir = tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = CacheStore(storage: FileStorage(appKey: testAppKey, directory: dir), reporter: .none)
        #expect(await store.load() == nil)
        let saved = try record()
        await store.save(saved)
        #expect(await store.load() == saved)
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("\(testAppKey).json").path))
        await store.clear()
        #expect(await store.load() == nil)
        await store.clear()
    }

    @Test func corruptFileCountsAsNoRecord() async throws {
        let dir = tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = FileStorage(appKey: testAppKey, directory: dir)
        try storage.save(Data("{not json".utf8))
        let errors = ErrorLog()
        let store = CacheStore(storage: storage, reporter: ErrorReporter { errors.add($0) })
        #expect(await store.load() == nil)
        #expect(errors.all == [.storage("corrupt record")])
        await store.save(try record())
        #expect(await store.load() != nil)
    }

    @Test func hostileAppKeyStaysInsideTheDirectory() throws {
        let dir = tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileStorage(appKey: "../../evil/key", directory: dir).save(Data("x".utf8))
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(names == ["______evil_key.json"])
    }

    @Test func recordIsPersistedAsJSONWithEpochMilliseconds() async throws {
        let dir = tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = FileStorage(appKey: testAppKey, directory: dir)
        await CacheStore(storage: storage, reporter: .none).save(try record())
        let json = try JSONSerialization.jsonObject(with: try #require(try storage.load())) as? [String: Any]
        #expect(json?["fetchedAt"] as? Int64 == 1_800_000_000_000)
        #expect((json?["dismissals"] as? [String: Int])?["a"] == 5)
        #expect((json?["requestKey"] as? [String: Any])?["platform"] as? String == "ios")
    }
}

@Suite struct StateMachineTests {
    @Test func changedRequestKeyDiscardsRecordAndDismissals() async throws {
        let storage = MemoryStorage()
        let first = Harness([try okBody("soft_update.json")], version: "1.0.0", storage: storage)
        first.clock.set(1_000)
        _ = await first.machine.check()
        _ = await first.machine.dismissSoftUpdate()
        #expect(await first.store.load()?.dismissals.isEmpty == false)
        let second = Harness([try okBody("soft_update.json")], version: "1.0.1", storage: storage)
        second.clock.set(2_000)
        let decision = await second.machine.check()
        #expect(decision.source == .network)
        #expect(decision.shouldPrompt)
        #expect(await second.store.load()?.dismissals.isEmpty == true)
    }

    @Test func osVersionAloneNeverDiscardsTheRecord() async throws {
        let storage = MemoryStorage()
        let first = Harness([try okBody("force_update.json")], osVersion: "17.4", storage: storage)
        first.clock.set(1_000)
        _ = await first.machine.check()
        #expect(query(first.transport.requests[0])["os_version"] == "17.4")
        let second = Harness([], osVersion: "17.4.1", storage: storage)
        second.clock.set(2_000)
        let decision = await second.machine.check()
        #expect(decision.source == .cache)
        #expect(second.transport.requests.isEmpty)
        second.clock.set(1_000 + 301_000)
        second.transport.push([try okBody("ok.json")])
        _ = await second.machine.check()
        #expect(query(second.transport.requests[0])["os_version"] == "17.4.1")
    }

    @Test func clockRollbackForcesARefetchAndClearsOnFailure() async throws {
        let h = Harness([try okBody("force_update.json")])
        h.clock.set(10_000_000)
        _ = await h.machine.check()
        h.clock.set(5_000_000)
        h.transport.push([.timeout, .timeout])
        let decision = await h.machine.check()
        #expect(decision.status == .ok && decision.source == .fallback)
        #expect(h.transport.requests.count == 3)
        #expect(await h.store.load() == nil)
    }

    @Test func dismissalSurvivesAFailedCheckThatClearsTheBlockingCache() async throws {
        let h = Harness([try okBody("soft_update.json")])
        h.clock.set(1_000)
        _ = await h.machine.check()
        _ = await h.machine.dismissSoftUpdate()
        h.clock.set(1_000 + 700_000)
        h.transport.push([try okBody("force_update.json")])
        #expect(await h.machine.check().status == .forceUpdate)
        h.clock.set(1_000 + 700_000 + 90_000_000)
        h.transport.push([.networkError("x"), .networkError("x")])
        #expect(await h.machine.check().source == .fallback)
        let kept = try #require(await h.store.load())
        #expect(kept.response == nil)
        #expect(kept.dismissals.count == 1)
        #expect(h.errors.all.last == .network("x"))
    }

    @Test func concurrentChecksShareOneRequest() async throws {
        let h = Harness([try okBody("force_update.json")])
        h.clock.set(1_000)
        h.transport.gate = { try? await Task.sleep(nanoseconds: 100_000_000) }
        async let a = h.machine.check()
        async let b = h.machine.check()
        async let c = h.machine.check(force: true)
        let results = await [a, b, c]
        #expect(h.transport.requests.count == 1)
        #expect(results.allSatisfy { $0 == results[0] && $0.status == .forceUpdate })
    }

    @Test func resetDeletesTheRecordAndStartsNoRequest() async throws {
        let h = Harness([try okBody("soft_update.json")])
        h.clock.set(1_000)
        _ = await h.machine.check()
        _ = await h.machine.dismissSoftUpdate()
        #expect(await h.machine.reset() == .fallback)
        #expect(h.storage.current == nil)
        #expect(h.transport.requests.count == 1)
        h.transport.push([try okBody("soft_update.json")])
        let next = await h.machine.check()
        #expect(next.source == .network && next.shouldPrompt)
        #expect(h.transport.requests.count == 2)
    }

    @Test func failuresResolveToOkAndReachTheReporter() async {
        let h = Harness([.response(status: 404, body: Data())])
        h.clock.set(1_000)
        let decision = await h.machine.check()
        #expect(decision == .fallback)
        #expect(h.errors.all == [.httpStatus(404)])
    }

    @Test func missingAppVersionFailsOpenWithoutIO() async {
        let h = Harness([], version: " ")
        #expect(await h.machine.check() == .fallback)
        #expect(h.transport.requests.isEmpty)
        #expect(h.storage.calls == 0)
        #expect(h.errors.all == [.invalidConfiguration("app version unavailable")])
    }

    @Test func osVersionFormatting() {
        #expect(formatOSVersion(major: 17, minor: 4, patch: 0) == "17.4")
        #expect(formatOSVersion(major: 17, minor: 4, patch: 1) == "17.4.1")
        #expect(formatOSVersion(major: 18, minor: 0, patch: 0) == "18.0")
    }

    @Test func okAndUnknownStatusKeepRevisionAndRuleId() throws {
        let ok = try #require(ResponseParser.parse(try fixtureData("ok.json")))
        #expect(ok.status == .ok && ok.revision == 42)
        let body = Data(#"{"status":"brand_new","revision":7,"rule_id":"rul_x","cache":{"ttl_seconds":60,"stale_if_error_seconds":0}}"#.utf8)
        let unknown = try #require(ResponseParser.parse(body))
        #expect(unknown.status == .ok && unknown.revision == 7 && unknown.ruleId == "rul_x")
    }

    @Test func okDecisionExposesRevision() async throws {
        let h = Harness([try okBody("ok.json")])
        h.clock.set(1_000)
        #expect(await h.machine.check().revision == 42)
    }

    @Test func resetDuringAnInFlightCheckDropsItAndTheNextCheckFetches() async throws {
        let h = Harness([try okBody("force_update.json"), try okBody("force_update.json")])
        h.clock.set(1_000)
        let latch = Latch()
        h.transport.gate = { await latch.wait() }
        async let stale = h.machine.check()
        #expect(await eventually { await latch.entered == 1 })
        #expect(await h.machine.reset() == .fallback)
        async let next = h.machine.check()
        #expect(await eventually { await latch.entered == 2 })
        await latch.open()
        _ = await stale
        let fresh = await next
        #expect(fresh.status == .forceUpdate && fresh.source == .network)
        #expect(h.transport.requests.count == 2)
        #expect(await h.machine.check().source == .cache)
        #expect(h.published.all.map(\.status) == [.ok, .forceUpdate, .forceUpdate])
    }

    @Test func forcedCheckJoiningACacheAnsweredCheckStillFetches() async throws {
        let blocking = BlockingStorage()
        let h = Harness([try okBody("soft_update.json")], storageOverride: blocking)
        h.clock.set(1_000)
        _ = await h.machine.check()
        h.transport.push([try okBody("force_update.json")])
        blocking.blockLoad(number: 1)
        async let hit = h.machine.check()
        #expect(await eventually { blocking.isBlocked })
        async let forced = h.machine.check(force: true)
        try await Task.sleep(nanoseconds: 50_000_000)
        blocking.release()
        let results = await (hit, forced)
        #expect(results.0.source == .cache)
        #expect(results.1.source == .network && results.1.status == .forceUpdate)
        #expect(h.transport.requests.count == 2)
    }

    @Test func resetDuringACacheHitLoadSuppressesTheStaleEmit() async throws {
        let blocking = BlockingStorage()
        let h = Harness([try okBody("force_update.json")], storageOverride: blocking)
        h.clock.set(1_000)
        _ = await h.machine.check()
        blocking.blockLoad(number: 1)
        async let hit = h.machine.check()
        #expect(await eventually { blocking.isBlocked })
        async let reset = h.machine.reset()
        try await Task.sleep(nanoseconds: 50_000_000)
        blocking.release()
        _ = await (hit, reset)
        #expect(h.published.all.map(\.source) == [.network, .fallback])
        #expect(blocking.inner.current == nil)
    }

    @Test func dismissalSavedWhileARefetchRunsIsNotOverwritten() async throws {
        let blocking = BlockingStorage()
        let h = Harness([try okBody("soft_update.json")], storageOverride: blocking)
        h.clock.set(1_000)
        _ = await h.machine.check()
        h.transport.push([try okBody("soft_update.json")])
        blocking.blockSave(number: 1)
        async let dismissed = h.machine.dismissSoftUpdate()
        #expect(await eventually { blocking.isBlocked })
        async let refetch = h.machine.check(force: true)
        try await Task.sleep(nanoseconds: 100_000_000)
        blocking.release()
        let results = await (dismissed, refetch)
        #expect(results.1.source == .network)
        #expect(results.1.shouldPrompt == false)
        #expect(await h.store.load()?.dismissals.count == 1)
    }
}
