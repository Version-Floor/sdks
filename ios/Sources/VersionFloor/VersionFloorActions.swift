import Foundation

/// What a screen can do. Every call completes without throwing.
public struct VersionFloorActions: Sendable {
    private let openStoreAction: @Sendable () async -> Bool
    private let dismissAction: @Sendable () async -> Void
    private let openLinkAction: @Sendable () async -> Bool

    /// The action set of the configured SDK is built for you; this exists for previews and tests.
    public init(
        openStore: @escaping @Sendable () async -> Bool,
        dismissSoftUpdate: @escaping @Sendable () async -> Void,
        openMaintenanceLink: @escaping @Sendable () async -> Bool
    ) {
        openStoreAction = openStore
        dismissAction = dismissSoftUpdate
        openLinkAction = openMaintenanceLink
    }

    /// Opens the store page. Returns false when it could not be opened.
    @discardableResult public func openStore() async -> Bool { await openStoreAction() }

    /// Hides the soft update and remembers the dismissal.
    public func dismissSoftUpdate() async { await dismissAction() }

    /// Opens the maintenance link. Returns false when it could not be opened.
    @discardableResult public func openMaintenanceLink() async -> Bool { await openLinkAction() }
}
