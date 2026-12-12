import Foundation
import Testing

@testable import VersionFloor

@MainActor final class RecordingOpener: URLOpening {
    private(set) var opened: [URL] = []
    var result = true

    func open(_ url: URL) async -> Bool {
        opened.append(url)
        return result
    }
}

final class Collector<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [T] = []

    func add(_ item: T) {
        lock.lock()
        items.append(item)
        lock.unlock()
    }

    var all: [T] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }
}

func makeSDK(
    _ outcomes: [TransportResult] = [], options: VersionFloorOptions = VersionFloorOptions(autoCheck: false),
    opener: RecordingOpener? = nil, storage: MemoryStorage = MemoryStorage(), osMinor: Int = 4,
    foreground: (center: NotificationCenter, name: Notification.Name)? = nil
) -> (sdk: VersionFloor, transport: QueueTransport, storage: MemoryStorage, clock: ManualClock) {
    let transport = QueueTransport(outcomes)
    let clock = ManualClock()
    clock.set(1_800_000_000_000)
    var env = Environment()
    env.clock = clock
    env.transport = { _ in transport }
    env.storage = { _ in storage }
    env.appInfo = { ("2.0.0", "57", "tr-TR") }
    env.osVersion = { formatOSVersion(major: 17, minor: osMinor, patch: 0) }
    env.sleep = { _ in }
    env.foregroundName = foreground?.name
    if let foreground { env.foregroundCenter = foreground.center }
    if let opener { env.opener = opener }
    let sdk = VersionFloor()
    sdk.configure(appKey: testAppKey, options: options, environment: env)
    return (sdk, transport, storage, clock)
}

@Suite struct VersionFloorTests {
    @Test func defaultsAreTheDocumentedOnes() {
        let o = VersionFloorOptions()
        #expect(o.baseURL.absoluteString == "https://check.versionfloor.invalid")
        #expect(o.requestTimeout == 5)
        #expect(o.autoCheck && o.enabled && !o.holdUntilFirstDecision)
        #expect(o.logLevel == .warning)
        #expect(o.onError == nil && o.appVersion == nil && o.buildNumber == nil && o.locale == nil)
        let labels = Mirror(reflecting: o).children.compactMap(\.label)
        #expect(labels.count == 10)
        #expect(!labels.contains { $0.lowercased().contains("os") })
    }

    @Test func hostsCanBuildANonOkDecisionForPreviewsAndTests() throws {
        let store = try #require(URL(string: "https://apps.apple.com/app/id1"))
        let update = UpdateInfo(storeURL: store, title: "Update required", message: "Please update.")
        let forced = Decision(status: .forceUpdate, update: update)
        #expect(forced.status == .forceUpdate && forced.source == .network && !forced.shouldPrompt)
        #expect(forced.update == update && forced.maintenance == nil)
        #expect(Decision(status: .softUpdate, update: update).shouldPrompt)
        #expect(!Decision(status: .softUpdate, shouldPrompt: false, update: update).shouldPrompt)
        let link = MaintenanceLink(label: "Status", url: store)
        let info = MaintenanceInfo(title: "Maintenance", message: "Back soon.", link: link)
        let down = Decision(status: .maintenance, source: .cache, maintenance: info, revision: 3, ruleId: "r1")
        #expect(down.maintenance?.link == link && down.revision == 3 && down.ruleId == "r1")
        #expect(VersionFloorScreen(forced) == .forceUpdate && VersionFloorScreen(down) == .maintenance)
        #expect(Decision(status: .ok, source: .fallback) == .fallback)
    }

    @Test func decisionIsOkFallbackBeforeConfigureAndCheckNeverThrows() async {
        let sdk = VersionFloor()
        #expect(sdk.decision == .fallback)
        #expect(await sdk.check() == .fallback)
    }

    @Test func configureDoesNoIOAndAutoCheckFalseSendsNothing() {
        let s = makeSDK()
        #expect(s.storage.calls == 0)
        #expect(s.transport.requests.isEmpty)
        #expect(s.sdk.decision == .fallback)
    }

    @Test func detectionFillsTheRequestAndOptionsOverride() async throws {
        let s = makeSDK([try okBody("ok.json")])
        _ = await s.sdk.check()
        #expect(query(s.transport.requests[0]) == ["platform": "ios", "version": "2.0.0", "build": "57", "locale": "tr-TR", "os_version": "17.4"])
        #expect(s.transport.requests[0].headers == ["X-VersionFloor-SDK": "ios/\(VersionFloor.sdkVersion)"])
        let o = makeSDK(
            [try okBody("ok.json")],
            options: VersionFloorOptions(appVersion: "9.9", buildNumber: "1", locale: "de-DE", autoCheck: false))
        _ = await o.sdk.check()
        #expect(query(o.transport.requests[0]) == ["platform": "ios", "version": "9.9", "build": "1", "locale": "de-DE", "os_version": "17.4"])
    }

    @Test func autoCheckStartsOneCheckWithoutBlocking() async throws {
        let s = makeSDK([try okBody("force_update.json")], options: VersionFloorOptions(autoCheck: true))
        for _ in 0..<200 where s.sdk.decision.status == .ok { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(s.sdk.decision.status == .forceUpdate)
        #expect(s.transport.requests.count == 1)
    }

    @Test func secondConfigureIsIgnored() async {
        let s = makeSDK(options: VersionFloorOptions(autoCheck: false, enabled: false))
        var env = Environment()
        env.transport = { _ in QueueTransport() }
        s.sdk.configure(appKey: testAppKey, options: VersionFloorOptions(autoCheck: false), environment: env)
        #expect(await s.sdk.check() == .fallback)
        #expect(s.transport.requests.isEmpty)
        #expect(s.storage.calls == 0)
    }

    @Test func disabledDoesNoIO() async {
        let s = makeSDK(options: VersionFloorOptions(enabled: false))
        #expect(await s.sdk.check(force: true) == .fallback)
        #expect(s.transport.requests.isEmpty && s.storage.calls == 0)
    }

    @Test func streamYieldsCurrentValueFirstThenChanges() async throws {
        let s = makeSDK([try okBody("soft_update.json")])
        var stream = s.sdk.decisions.makeAsyncIterator()
        #expect(await stream.next() == .fallback)
        _ = await s.sdk.check()
        let next = await stream.next()
        #expect(next?.status == .softUpdate)
        var late = s.sdk.decisions.makeAsyncIterator()
        #expect(await late.next()?.status == .softUpdate)
    }

    @Test func dismissThenResetAndNextCheckFetches() async throws {
        let s = makeSDK([try okBody("soft_update.json"), try okBody("soft_update.json")])
        #expect(await s.sdk.check().shouldPrompt)
        await s.sdk.dismissSoftUpdate()
        #expect(s.sdk.decision.shouldPrompt == false)
        #expect(s.sdk.decision.source == .network)
        await s.sdk.reset()
        #expect(s.sdk.decision == .fallback)
        #expect(s.storage.current == nil)
        #expect(s.transport.requests.count == 1)
        let again = await s.sdk.check()
        #expect(again.shouldPrompt && again.source == .network)
        #expect(s.transport.requests.count == 2)
    }

    @Test @MainActor func openActionsUseTheOpenerAndRefuseOtherSchemes() async throws {
        let opener = RecordingOpener()
        let s = makeSDK([try okBody("force_update.json")], opener: opener)
        await s.sdk.openStore()
        #expect(opener.opened.isEmpty)
        _ = await s.sdk.check()
        await s.sdk.openStore()
        #expect(opener.opened.map(\.absoluteString) == ["https://apps.apple.com/app/id123456789"])
        await s.sdk.openMaintenanceLink()
        #expect(opener.opened.count == 1)
    }

    @Test @MainActor func hostileURLIsNeverOpenedAndReachesOnError() async throws {
        let opener = RecordingOpener()
        let errors = Collector<VersionFloorError>()
        let s = makeSDK(options: VersionFloorOptions(autoCheck: false, onError: { errors.add($0) }), opener: opener)
        await s.sdk.open(try #require(URL(string: "javascript:alert(1)")))
        await s.sdk.open(try #require(URL(string: "file:///etc/hosts")))
        #expect(opener.opened.isEmpty)
        #expect(errors.all == [.urlRejected("javascript"), .urlRejected("file")])
    }

    @Test @MainActor func failedOpenReachesOnError() async throws {
        let opener = RecordingOpener()
        opener.result = false
        let errors = Collector<VersionFloorError>()
        let s = makeSDK(
            [try okBody("maintenance_with_link.json")],
            options: VersionFloorOptions(autoCheck: false, onError: { errors.add($0) }), opener: opener)
        _ = await s.sdk.check()
        await s.sdk.openMaintenanceLink()
        #expect(opener.opened.map(\.absoluteString) == ["https://status.example.com"])
        #expect(errors.all == [.urlOpenFailed])
    }

    @Test @MainActor func onErrorRunsOnTheMainActorForFailedChecks() async {
        let errors = Collector<VersionFloorError>()
        let s = makeSDK(
            [.response(status: 400, body: Data())],
            options: VersionFloorOptions(autoCheck: false, onError: { error in
                MainActor.assertIsolated()
                errors.add(error)
            }))
        #expect(await s.sdk.check() == .fallback)
        #expect(errors.all == [.httpStatus(400)])
    }
}
