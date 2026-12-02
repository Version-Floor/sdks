import Foundation
import os

#if canImport(UIKit)
    import UIKit
#endif

/// How much the SDK logs through `os.Logger`.
public enum VersionFloorLogLevel: Int, Sendable, Comparable {
    /// Nothing is logged.
    case none = 0
    /// Failures only.
    case error
    /// Failures and recoverable problems.
    case warning
    /// Lifecycle events.
    case info
    /// Request and state machine detail.
    case debug

    /// Orders levels from `none` to `debug`.
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Settings passed to `configure`. Every value has a default.
public struct VersionFloorOptions: Sendable {
    /// The one constant holding the production decision host (placeholder until the domain decision).
    public static let defaultBaseURL = URL(string: "https://check.versionfloor.invalid")!

    /// Decision API host.
    public var baseURL: URL
    /// App version to send; defaults to `CFBundleShortVersionString`.
    public var appVersion: String?
    /// Build number to send; defaults to `CFBundleVersion`.
    public var buildNumber: String?
    /// Locale to send; defaults to the first preferred language.
    public var locale: String?
    /// Request timeout in seconds.
    public var requestTimeout: TimeInterval
    /// Run one check as soon as `configure` is called.
    public var autoCheck: Bool
    /// When false the SDK never calls the network and the decision stays `ok`.
    public var enabled: Bool
    /// Hold the SwiftUI content behind a blank view until the first decision, for at most 2 seconds.
    public var holdUntilFirstDecision: Bool
    /// Log threshold.
    public var logLevel: VersionFloorLogLevel
    /// Called on the main actor with every check failure.
    public var onError: (@Sendable @MainActor (VersionFloorError) -> Void)?

    /// Creates options; see each property for its default.
    public init(
        baseURL: URL = VersionFloorOptions.defaultBaseURL, appVersion: String? = nil,
        buildNumber: String? = nil, locale: String? = nil, requestTimeout: TimeInterval = 5,
        autoCheck: Bool = true, enabled: Bool = true, holdUntilFirstDecision: Bool = false,
        logLevel: VersionFloorLogLevel = .warning,
        onError: (@Sendable @MainActor (VersionFloorError) -> Void)? = nil
    ) {
        self.baseURL = baseURL
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.locale = locale
        self.requestTimeout = requestTimeout
        self.autoCheck = autoCheck
        self.enabled = enabled
        self.holdUntilFirstDecision = holdUntilFirstDecision
        self.logLevel = logLevel
        self.onError = onError
    }
}

/// Everything the SDK touches outside itself, replaceable in tests.
struct Environment: Sendable {
    var clock: any Clock = SystemClock()
    var transport: (@Sendable (TimeInterval) -> any Transport) = { URLSessionTransport(timeout: $0) }
    var storage: (@Sendable (String) -> any Storage) = { FileStorage(appKey: $0) }
    var opener: any URLOpening = makeDefaultOpener()
    var osVersion: @Sendable () -> String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return formatOSVersion(major: v.majorVersion, minor: v.minorVersion, patch: v.patchVersion)
    }
    var appInfo: @Sendable () -> (version: String?, build: String?, locale: String?) = {
        let info = Bundle.main.infoDictionary
        return (
            info?["CFBundleShortVersionString"] as? String, info?["CFBundleVersion"] as? String,
            Locale.preferredLanguages.first
        )
    }
    var sleep: @Sendable (UInt64) async -> Void = { try? await Task.sleep(nanoseconds: $0) }
    var foregroundCenter: NotificationCenter = .default
    var foregroundName: Notification.Name? = defaultForegroundName
}

#if canImport(UIKit)
    private let defaultForegroundName: Notification.Name? = UIApplication.willEnterForegroundNotification
#else
    private let defaultForegroundName: Notification.Name? = nil
#endif

/// The SDK entry point. Use `VersionFloor.shared`.
public final class VersionFloor: @unchecked Sendable {
    /// SDK version sent in the `X-VersionFloor-SDK` header.
    public static let sdkVersion = "0.1.0"
    /// The process-wide instance.
    public static let shared = VersionFloor()

    // A class so the compiler emits no value witnesses for this large aggregate; every access holds `lock`.
    private final class State {
        var machine: StateMachine?
        var options: VersionFloorOptions?
        var opener: any URLOpening = UnavailableURLOpener()
        var current: Decision = .fallback
        var continuations: [UUID: AsyncStream<Decision>.Continuation] = [:]
        var firstResolved = false
        var firstWaiters: [UUID: CheckedContinuation<Void, Never>] = [:]
        var foregroundObserver: (any NSObjectProtocol)?
    }

    private let lock = NSLock()
    private let state = State()

    init() {}

    /// Configures the SDK once. A second call is ignored. Does no disk or network IO.
    public static func configure(appKey: String, options: VersionFloorOptions = VersionFloorOptions()) {
        shared.configure(appKey: appKey, options: options, environment: Environment())
    }

    func configure(appKey: String, options: VersionFloorOptions, environment env: Environment) {
        let trimmedKey = appKey.trimmingCharacters(in: .whitespacesAndNewlines)
        lock.lock()
        if state.machine != nil {
            lock.unlock()
            log(options.logLevel, .warning, "configure called twice; the second call is ignored")
            return
        }
        let reporter = ErrorReporter { [options] error in
            log(options.logLevel, .warning, "check failed: \(error)")
            await MainActor.run { options.onError?(error) }
        }
        let client = DecisionClient(
            baseURL: options.baseURL, transport: env.transport(options.requestTimeout),
            sdkHeader: "ios/\(Self.sdkVersion)", timeout: options.requestTimeout, sleep: env.sleep)
        let machine = StateMachine(
            appKey: trimmedKey, enabled: options.enabled && !trimmedKey.isEmpty,
            detect: {
                let info = env.appInfo()
                return DetectedEnvironment(
                    version: options.appVersion ?? info.version,
                    build: options.buildNumber ?? info.build,
                    locale: options.locale ?? info.locale, osVersion: env.osVersion())
            },
            clock: env.clock,
            store: CacheStore(storage: env.storage(trimmedKey), reporter: reporter),
            client: client, reporter: reporter,
            publish: { [weak self] in self?.publish($0) })
        state.machine = machine
        state.options = options
        state.opener = env.opener
        lock.unlock()
        if trimmedKey.isEmpty {
            Task { await reporter.report(.invalidConfiguration("empty app key")) }
        }
        // 06 section 4: every transition to foreground checks, with or without a UI layer.
        if let name = env.foregroundName {
            let token = env.foregroundCenter.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                Task { _ = await self?.check() }
            }
            locked { $0.foregroundObserver = token }
        }
        if options.autoCheck {
            Task {
                _ = await machine.check()
                markResolved()
            }
        }
    }

    /// The current decision: `ok` with source `fallback` until the first resolution.
    public var decision: Decision {
        lock.lock()
        defer { lock.unlock() }
        return state.current
    }

    /// A new stream per access. It yields the current value first, then every change.
    public var decisions: AsyncStream<Decision> {
        let id = UUID()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            lock.lock()
            state.continuations[id] = continuation
            continuation.yield(state.current)
            lock.unlock()
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.state.continuations[id] = nil
                self.lock.unlock()
            }
        }
    }

    /// Resolves the decision. Never throws; failures resolve to `ok` and reach `onError`.
    @discardableResult
    public func check(force: Bool = false) async -> Decision {
        guard let machine = currentMachine else {
            log(.warning, .warning, "check called before configure")
            return decision
        }
        let result = await machine.check(force: force)
        markResolved()
        return result
    }

    /// Opens the store URL of the current update decision, if there is one.
    public func openStore() async { _ = await openStoreResult() }

    /// Opens the support link of the current maintenance decision, if there is one.
    public func openMaintenanceLink() async { _ = await openMaintenanceLinkResult() }

    /// False when there is nothing to open or the URL was refused or not opened.
    func openStoreResult() async -> Bool {
        let current = decision
        guard current.status == .softUpdate || current.status == .forceUpdate,
            let url = current.update?.storeURL
        else { return false }
        return await open(url)
    }

    func openMaintenanceLinkResult() async -> Bool {
        guard decision.status == .maintenance, let url = decision.maintenance?.link?.url else { return false }
        return await open(url)
    }

    /// `cache.ttl_seconds` of the response behind the current decision; nil before one exists.
    func cacheTTL() async -> TimeInterval? { await currentMachine?.cacheTTL }

    /// Returns once the first check has finished, whatever its outcome, or when the calling task is cancelled.
    func firstResolution() async {
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                lock.lock()
                if state.firstResolved || Task.isCancelled {
                    lock.unlock()
                    continuation.resume()
                } else {
                    state.firstWaiters[id] = continuation
                    lock.unlock()
                }
            }
        } onCancel: {
            lock.lock()
            let waiter = state.firstWaiters.removeValue(forKey: id)
            lock.unlock()
            waiter?.resume()
        }
    }

    private func markResolved() {
        lock.lock()
        state.firstResolved = true
        let waiters = Array(state.firstWaiters.values)
        state.firstWaiters = [:]
        lock.unlock()
        waiters.forEach { $0.resume() }
    }

    /// Hides the soft update card until its re-prompt interval has passed.
    public func dismissSoftUpdate() async {
        guard let machine = currentMachine else { return }
        _ = await machine.dismissSoftUpdate()
    }

    /// Deletes the persisted record including dismissals. The next check fetches.
    public func reset() async {
        guard let machine = currentMachine else { return }
        _ = await machine.reset()
    }

    var holdUntilFirstDecision: Bool { locked { $0.options }?.holdUntilFirstDecision ?? false }

    private var currentMachine: StateMachine? { locked { $0.machine } }

    private func locked<T>(_ read: (State) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return read(state)
    }

    @discardableResult
    func open(_ url: URL) async -> Bool {
        let (options, opener) = locked { ($0.options, $0.opener) }
        let level = options?.logLevel ?? .warning
        guard let scheme = url.scheme?.lowercased(), allowedURLSchemes.contains(scheme) else {
            log(level, .warning, "refused to open a URL with a disallowed scheme")
            await report(.urlRejected(url.scheme ?? ""))
            return false
        }
        if await opener.open(url) == false {
            await report(.urlOpenFailed)
            return false
        }
        return true
    }

    private func report(_ error: VersionFloorError) async {
        let handler = locked { $0.options }?.onError
        await MainActor.run { handler?(error) }
    }

    @MainActor private func publish(_ decision: Decision) {
        lock.lock()
        let changed = state.current != decision
        state.current = decision
        let targets = changed ? Array(state.continuations.values) : []
        lock.unlock()
        for continuation in targets { continuation.yield(decision) }
    }
}

private let logger = Logger(subsystem: "dev.versionfloor", category: "sdk")

private func log(_ configured: VersionFloorLogLevel, _ level: VersionFloorLogLevel, _ message: String) {
    guard configured >= level, level != .none else { return }
    switch level {
    case .error: logger.error("\(message, privacy: .public)")
    case .warning: logger.warning("\(message, privacy: .public)")
    case .info: logger.info("\(message, privacy: .public)")
    default: logger.debug("\(message, privacy: .public)")
    }
}
