import Combine
import Foundation

/// Which screen a decision shows. Pure mapping, no UI types, so it runs in `swift test` on macOS.
enum VersionFloorScreen: Equatable, Sendable {
    case none, forceUpdate, maintenance, softUpdate

    init(_ decision: Decision) {
        switch decision.status {
        case .forceUpdate where decision.update != nil: self = .forceUpdate
        case .maintenance where decision.maintenance != nil: self = .maintenance
        case .softUpdate where decision.shouldPrompt && decision.update != nil: self = .softUpdate
        default: self = .none
        }
    }

    var isBlocking: Bool { self == .forceUpdate || self == .maintenance }
}

/// What the presentation model needs from the SDK, replaceable in tests.
protocol PresentationEngine: Sendable {
    var decision: Decision { get }
    var decisions: AsyncStream<Decision> { get }
    func refresh(force: Bool) async
    func firstResolution() async
    func cacheTTL() async -> TimeInterval?
    func openStoreResult() async -> Bool
    func openMaintenanceLinkResult() async -> Bool
    func dismissSoftUpdate() async
}

extension VersionFloor: PresentationEngine {
    func refresh(force: Bool) async { _ = await check(force: force) as Decision }
}

/// Date and time in the device locale and time zone, with no added words.
func formatMaintenanceEnd(
    _ date: Date, locale: Locale = .autoupdatingCurrent, timeZone: TimeZone = .autoupdatingCurrent
) -> String {
    date.formatted(Date.FormatStyle(date: .numeric, time: .shortened, locale: locale, timeZone: timeZone))
}

let holdCap: TimeInterval = 2

/// State behind the SwiftUI gate and the UIKit presenter: visible screen, hold, polling, triggers.
@MainActor final class PresentationModel: ObservableObject {
    typealias Sleep = @Sendable (TimeInterval) async -> Void

    @Published private(set) var decision: Decision
    @Published private(set) var isHolding: Bool

    private let engine: any PresentationEngine
    private let sleep: Sleep
    private var foreground = true
    private var started = false
    private var observer: Task<Void, Never>?
    private var holdTimer: Task<Void, Never>?
    private var holdWatcher: Task<Void, Never>?
    private var poller: Task<Void, Never>?
    private var pollID = 0

    init(
        engine: any PresentationEngine, hold: Bool,
        sleep: @escaping Sleep = { try? await Task.sleep(nanoseconds: UInt64(max($0, 0) * 1_000_000_000)) }
    ) {
        self.engine = engine
        self.sleep = sleep
        decision = engine.decision
        isHolding = hold
    }

    var screen: VersionFloorScreen { VersionFloorScreen(decision) }

    /// Called after a decision that shows a blocking screen is applied.
    var onBlockingScreen: (@MainActor () -> Void)?
    var isPolling: Bool { poller != nil }

    var actions: VersionFloorActions {
        let engine = engine
        return VersionFloorActions(
            openStore: { await engine.openStoreResult() }, dismissSoftUpdate: { await engine.dismissSoftUpdate() },
            openMaintenanceLink: { await engine.openMaintenanceLinkResult() })
    }

    /// Starts observing the SDK. Safe to call again; `stop()` undoes it.
    func start() {
        guard !started else { return }
        started = true
        let engine = engine
        apply(engine.decision)
        observer = Task { [weak self] in
            for await value in engine.decisions {
                guard let self else { return }
                self.apply(value)
            }
        }
        if isHolding {
            let nap = sleep
            holdTimer = Task { [weak self] in
                await nap(holdCap)
                if !Task.isCancelled { self?.release() }
            }
            holdWatcher = Task { [weak self] in
                await engine.firstResolution()
                if !Task.isCancelled { self?.release() }
            }
        }
    }

    /// Cancels every task the model started.
    func stop() {
        started = false
        for task in [observer, holdTimer, holdWatcher, poller] { task?.cancel() }
        observer = nil
        holdTimer = nil
        holdWatcher = nil
        poller = nil
    }

    /// The scene became active. The foreground check itself lives in the core (`VersionFloor.configure`).
    func sceneDidActivate() { setForeground(true) }

    func setForeground(_ value: Bool) {
        foreground = value
        syncPolling()
    }

    func dismissSoftUpdate() async { await engine.dismissSoftUpdate() }

    private func apply(_ value: Decision) {
        decision = value
        if screen.isBlocking { onBlockingScreen?() }
        if isHolding, value.status != .ok { release() }
        syncPolling()
    }

    private func release() {
        holdTimer?.cancel()
        holdWatcher?.cancel()
        holdTimer = nil
        holdWatcher = nil
        if isHolding { isHolding = false }
    }

    /// Polls every `ttl_seconds` while the maintenance screen is visible and the scene is in the foreground.
    private func syncPolling() {
        let wanted = started && foreground && screen == .maintenance
        if !wanted {
            poller?.cancel()
            poller = nil
            pollID += 1
        } else if poller == nil {
            let engine = engine
            let nap = sleep
            pollID += 1
            let id = pollID
            poller = Task { [weak self] in
                while !Task.isCancelled {
                    guard let ttl = await engine.cacheTTL(), ttl > 0 else { break }
                    await nap(ttl)
                    if Task.isCancelled { return }
                    await engine.refresh(force: true)
                    if self == nil { return }
                }
                // Clear the handle so polling can start again; skip it if a newer poller replaced this one.
                if let self, self.pollID == id { self.poller = nil }
            }
        }
    }
}
