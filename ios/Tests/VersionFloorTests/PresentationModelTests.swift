import Foundation
import Testing

@testable import VersionFloor

/// Replaces `Task.sleep` in the model: records each request and waits until the test wakes it.
actor Sleeper {
    private(set) var requested: [TimeInterval] = []
    private var waiters: [Int: CheckedContinuation<Void, Never>] = [:]
    private var next = 0

    func sleep(_ seconds: TimeInterval) async {
        requested.append(seconds)
        let id = next
        next += 1
        await withTaskCancellationHandler {
            await withCheckedContinuation { waiters[id] = $0 }
        } onCancel: {
            Task { await self.wake(id) }
        }
    }

    private func wake(_ id: Int) { waiters.removeValue(forKey: id)?.resume() }

    func wakeAll() {
        let all = waiters
        waiters = [:]
        all.values.forEach { $0.resume() }
    }
}

/// Engine with a settable TTL and decision, for cases the real SDK cannot produce.
final class FakeEngine: PresentationEngine, @unchecked Sendable {
    private let lock = NSLock()
    private var _ttl: TimeInterval?
    let decision: Decision
    init(decision: Decision, ttl: TimeInterval?) {
        self.decision = decision
        _ttl = ttl
    }
    var ttl: TimeInterval? {
        get { lock.withLock { _ttl } }
        set { lock.withLock { _ttl = newValue } }
    }
    var decisions: AsyncStream<Decision> { AsyncStream { $0.yield(decision) } }
    func refresh(force: Bool) async {}
    func firstResolution() async {}
    func cacheTTL() async -> TimeInterval? { ttl }
    func openStoreResult() async -> Bool { true }
    func openMaintenanceLinkResult() async -> Bool { true }
    func dismissSoftUpdate() async {}
}

@MainActor func eventuallyOnMain(_ condition: @MainActor () async -> Bool) async -> Bool {
    for _ in 0..<300 {
        if await condition() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return false
}

@MainActor private func makeModel(
    _ sdk: VersionFloor, hold: Bool = false, sleeper: Sleeper = Sleeper()
) -> PresentationModel {
    PresentationModel(engine: sdk, hold: hold, sleep: { await sleeper.sleep($0) })
}

@Suite(.serialized) @MainActor struct PresentationModelTests {
    @Test func fixturesMapToTheirScreen() async throws {
        let cases: [(String, VersionFloorScreen)] = [
            ("ok.json", .none), ("unknown_status.json", .none), ("force_update.json", .forceUpdate),
            ("maintenance_with_link.json", .maintenance), ("soft_update.json", .softUpdate),
        ]
        for (name, screen) in cases {
            let s = makeSDK([try okBody(name)])
            _ = await s.sdk.check()
            let model = makeModel(s.sdk)
            model.start()
            #expect(model.screen == screen, "\(name)")
            #expect(screen.isBlocking == (screen == .forceUpdate || screen == .maintenance))
            model.stop()
        }
    }

    @Test func blockingScreensLeaveWhenALaterCheckReturnsAnotherStatus() async throws {
        let s = makeSDK([try okBody("force_update.json"), try okBody("ok.json")])
        _ = await s.sdk.check()
        let model = makeModel(s.sdk)
        model.start()
        #expect(model.screen == .forceUpdate)
        _ = await s.sdk.check(force: true)
        #expect(await eventuallyOnMain { model.screen == .none })
        model.stop()
    }

    @Test func softDismissalHidesTheCardUntilTheRepromptWindowPassesAlsoAfterRelaunch() async throws {
        let first = makeSDK([try okBody("soft_update.json")])
        _ = await first.sdk.check()
        let model = makeModel(first.sdk)
        model.start()
        #expect(model.screen == .softUpdate)
        await model.actions.dismissSoftUpdate()
        #expect(await eventuallyOnMain { model.screen == .none })
        model.stop()

        let relaunch = makeSDK([try okBody("soft_update.json")], storage: first.storage)
        relaunch.clock.set(1_800_000_000_000 + 60_000)
        #expect(await relaunch.sdk.check().shouldPrompt == false)
        #expect(VersionFloorScreen(relaunch.sdk.decision) == .none)

        let later = makeSDK([try okBody("soft_update.json")], storage: first.storage)
        later.clock.set(1_800_000_000_000 + 86_400_000 + 1)
        #expect(await later.sdk.check().shouldPrompt)
        #expect(VersionFloorScreen(later.sdk.decision) == .softUpdate)
    }

    @Test func foregroundCheckRunsInTheCoreWithoutAnyUI() async throws {
        let center = NotificationCenter()
        let name = Notification.Name("vf.test.foreground")
        let s = makeSDK([try okBody("force_update.json"), try okBody("ok.json")], foreground: (center, name))
        _ = await s.sdk.check()
        s.clock.set(1_800_000_000_000 + 400_000)
        center.post(name: name, object: nil)
        #expect(await eventually { s.transport.requests.count == 2 })
        #expect(await eventually { s.sdk.decision.status == .ok })
    }

    @Test func foregroundWithinTheTTLMakesNoRequest() async throws {
        let center = NotificationCenter()
        let name = Notification.Name("vf.test.foreground")
        let s = makeSDK([try okBody("force_update.json")], foreground: (center, name))
        _ = await s.sdk.check()
        center.post(name: name, object: nil)
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(s.transport.requests.count == 1)
    }

    @Test func sceneActivationWithAPresenterDoesNotAddASecondCheck() async throws {
        let center = NotificationCenter()
        let name = Notification.Name("vf.test.foreground")
        let s = makeSDK([try okBody("ok.json"), try okBody("ok.json")], foreground: (center, name))
        let model = makeModel(s.sdk)
        model.sceneDidActivate()
        #expect(s.transport.requests.count == 0)
        center.post(name: name, object: nil)
        #expect(await eventually { s.transport.requests.count == 1 })
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(s.transport.requests.count == 1)
    }

    @Test func maintenancePollsEveryTTLOnlyWhileVisibleAndForeground() async throws {
        let sleeper = Sleeper()
        let s = makeSDK([try okBody("maintenance_with_link.json"), try okBody("maintenance_with_link.json"), try okBody("ok.json")])
        _ = await s.sdk.check()
        let model = makeModel(s.sdk, sleeper: sleeper)
        model.start()
        #expect(model.isPolling)
        #expect(await eventuallyOnMain { await sleeper.requested == [60] })
        await sleeper.wakeAll()
        #expect(await eventually { s.transport.requests.count == 2 })
        #expect(await eventuallyOnMain { await sleeper.requested == [60, 60] })
        model.setForeground(false)
        #expect(model.isPolling == false)
        model.setForeground(true)
        #expect(model.isPolling)
        #expect(await eventuallyOnMain { await sleeper.requested.count == 3 })
        await sleeper.wakeAll()
        #expect(await eventuallyOnMain { model.screen == .none && !model.isPolling })
        model.stop()
        #expect(model.isPolling == false)
    }

    @Test func otherScreensNeverPoll() async throws {
        let s = makeSDK([try okBody("force_update.json")])
        _ = await s.sdk.check()
        let model = makeModel(s.sdk)
        model.start()
        #expect(model.isPolling == false)
        model.stop()
    }

    @Test func defaultDoesNotHoldAnything() async {
        let s = makeSDK(options: VersionFloorOptions(autoCheck: false))
        let model = makeModel(s.sdk)
        model.start()
        #expect(model.isHolding == false)
        model.stop()
    }

    @Test func holdEndsAtTheFirstResolutionEvenWhenOk() async throws {
        let sleeper = Sleeper()
        let s = makeSDK([try okBody("ok.json")])
        let model = makeModel(s.sdk, hold: true, sleeper: sleeper)
        model.start()
        #expect(model.isHolding)
        #expect(await eventuallyOnMain { await sleeper.requested == [2] })
        _ = await s.sdk.check()
        #expect(await eventuallyOnMain { !model.isHolding })
        model.stop()
    }

    @Test func holdEndsAfterTwoSecondsWhenNothingResolved() async {
        let sleeper = Sleeper()
        let s = makeSDK(options: VersionFloorOptions(autoCheck: false))
        let model = makeModel(s.sdk, hold: true, sleeper: sleeper)
        model.start()
        #expect(model.isHolding)
        #expect(await eventuallyOnMain { await sleeper.requested == [2] })
        await sleeper.wakeAll()
        #expect(await eventuallyOnMain { !model.isHolding })
        model.stop()
    }

    @Test func holdEndsAtOnceForABlockingDecision() async throws {
        let s = makeSDK([try okBody("force_update.json")])
        _ = await s.sdk.check()
        let model = makeModel(s.sdk, hold: true)
        model.start()
        #expect(model.isHolding == false)
        #expect(model.screen == .forceUpdate)
        model.stop()
    }

    @Test func failedOpenReportsFalseAndSuccessReportsTrue() async throws {
        let opener = RecordingOpener()
        let s = makeSDK([try okBody("force_update.json")], opener: opener)
        _ = await s.sdk.check()
        let actions = makeModel(s.sdk).actions
        #expect(await actions.openStore())
        opener.result = false
        #expect(await actions.openStore() == false)
        #expect(await actions.openMaintenanceLink() == false)
    }

    @Test func maintenanceEndUsesTheGivenLocaleAndTimeZoneWithoutExtraWords() {
        let date = Date(timeIntervalSince1970: 1_794_398_400)
        let utc = formatMaintenanceEnd(date, locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC")!)
        let istanbul = formatMaintenanceEnd(
            date, locale: Locale(identifier: "tr_TR"), timeZone: TimeZone(identifier: "Europe/Istanbul")!)
        #expect(utc.contains("12:00") && utc.contains("2026"))
        #expect(istanbul.contains("15:00") && istanbul.contains("11.11.2026"))
    }

    @Test func pollerHandleIsClearedWhenThereIsNoTTLSoPollingCanRestart() async throws {
        let s = makeSDK([try okBody("maintenance_with_link.json")])
        _ = await s.sdk.check()
        let engine = FakeEngine(decision: s.sdk.decision, ttl: nil)
        let sleeper = Sleeper()
        let model = PresentationModel(engine: engine, hold: false, sleep: { await sleeper.sleep($0) })
        model.start()
        #expect(await eventuallyOnMain { !model.isPolling })
        engine.ttl = 60
        model.setForeground(false)
        model.setForeground(true)
        #expect(model.isPolling)
        #expect(await eventuallyOnMain { await sleeper.requested == [60] })
        model.stop()
    }

    @Test func firstResolutionWaiterIsCancellable() async throws {
        let s = makeSDK(options: VersionFloorOptions(autoCheck: false))
        let done = Collector<Bool>()
        let waiting = Task {
            await s.sdk.firstResolution()
            done.add(true)
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(done.all.isEmpty)
        waiting.cancel()
        #expect(await eventually { !done.all.isEmpty })
        let early = Task {
            await s.sdk.firstResolution()
            done.add(true)
        }
        early.cancel()
        #expect(await eventually { done.all.count == 2 })
    }

    @Test func stoppingTheModelReleasesTheHoldWatcher() async throws {
        let s = makeSDK([try okBody("ok.json")])
        let model = makeModel(s.sdk, hold: true)
        model.start()
        model.stop()
        _ = await s.sdk.check()
        #expect(model.isHolding)
    }

    @Test func staleResultAfterResetDoesNotChangeTheCacheTTL() async throws {
        let h = Harness([try okBody("maintenance.json")])
        let latch = Latch()
        h.transport.gate = { await latch.wait() }
        let check = Task { await h.machine.check() }
        #expect(await eventually { await latch.entered == 1 })
        _ = await h.machine.reset()
        await latch.open()
        _ = await check.value
        #expect(await h.machine.cacheTTL == nil)
        h.transport.gate = nil
        h.transport.push([try okBody("maintenance.json")])
        _ = await h.machine.check()
        #expect(await h.machine.cacheTTL == 60)
    }
}
