#if canImport(UIKit)
import Combine
import SwiftUI
import UIKit

/// Overlay window that lets touches through unless a screen is up.
final class OverlayWindow: UIWindow {
    var passesTouches = true

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return passesTouches && hit === rootViewController?.view ? nil : hit
    }
}

/// Hosts the same SwiftUI screens as `VersionFloorView` in a window above the app's own windows.
@MainActor public final class VersionFloorPresenter {
    private static var presenters: [ObjectIdentifier: VersionFloorPresenter] = [:]

    private weak var scene: UIWindowScene?
    private let model: PresentationModel
    private var window: OverlayWindow?
    private var makeRoot: (() -> UIViewController)?
    private var screenWatcher: AnyCancellable?
    private var observers: [any NSObjectProtocol] = []

    /// Creates the overlay window for `scene`. A second call for the same scene returns the first presenter.
    @discardableResult
    public static func attach(
        to scene: UIWindowScene, theme: VersionFloorTheme = VersionFloorTheme(),
        forceUpdate: VersionFloorScreenBuilder? = nil, softUpdate: VersionFloorScreenBuilder? = nil,
        maintenance: VersionFloorScreenBuilder? = nil
    ) -> VersionFloorPresenter {
        attach(
            to: scene, model: PresentationModel(engine: VersionFloor.shared, hold: false), theme: theme,
            forceUpdate: forceUpdate, softUpdate: softUpdate, maintenance: maintenance)
    }

    @discardableResult
    static func attach(
        to scene: UIWindowScene, model: PresentationModel, theme: VersionFloorTheme = VersionFloorTheme(),
        forceUpdate: VersionFloorScreenBuilder? = nil, softUpdate: VersionFloorScreenBuilder? = nil,
        maintenance: VersionFloorScreenBuilder? = nil
    ) -> VersionFloorPresenter {
        if let existing = presenters[ObjectIdentifier(scene)], existing.scene === scene { return existing }
        let presenter = VersionFloorPresenter(scene: scene, model: model)
        presenters[ObjectIdentifier(scene)] = presenter
        presenter.install(theme: theme, forceUpdate: forceUpdate, softUpdate: softUpdate, maintenance: maintenance)
        return presenter
    }

    /// The window while attached, for tests.
    var overlayWindow: UIWindow? { window }
    var isAttached: Bool { window != nil }

    private init(scene: UIWindowScene, model: PresentationModel) {
        self.scene = scene
        self.model = model
    }

    private func install(
        theme: VersionFloorTheme, forceUpdate: VersionFloorScreenBuilder?, softUpdate: VersionFloorScreenBuilder?,
        maintenance: VersionFloorScreenBuilder?
    ) {
        guard let scene else { return }
        let model = model
        makeRoot = {
            let host = UIHostingController(
                rootView: VersionFloorOverlay(
                    model: model, theme: theme, forceUpdate: forceUpdate, softUpdate: softUpdate,
                    maintenance: maintenance))
            host.view.backgroundColor = .clear
            host.view.accessibilityViewIsModal = true
            return host
        }
        let window = OverlayWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.backgroundColor = .clear
        window.isHidden = true
        self.window = window

        screenWatcher = model.$decision.map(VersionFloorScreen.init).removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] in
            self?.show($0)
        }
        let center = NotificationCenter.default
        func observe(_ name: Notification.Name, _ handler: @escaping @MainActor (VersionFloorPresenter) -> Void) {
            observers.append(
                center.addObserver(forName: name, object: scene, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { if let self { handler(self) } }
                })
        }
        observe(UIScene.didActivateNotification) { $0.model.sceneDidActivate() }
        observe(UIScene.didEnterBackgroundNotification) { $0.model.setForeground(false) }
        observe(UIScene.didDisconnectNotification) { $0.detach() }
        model.start()
        if scene.activationState == .foregroundActive { model.sceneDidActivate() }
    }

    private func show(_ screen: VersionFloorScreen) {
        guard let window else { return }
        let wasHidden = window.isHidden
        window.passesTouches = screen == .none
        if screen == .none {
            window.isHidden = true
            window.rootViewController = nil
        } else if wasHidden {
            // A fresh host on every show, so no stale view survives a hide.
            window.rootViewController = makeRoot?()
            window.isHidden = false
            UIAccessibility.post(notification: .screenChanged, argument: window.rootViewController?.view)
        }
    }

    /// Removes the window and stops every task. Called when the scene disconnects.
    public func detach() {
        model.stop()
        screenWatcher = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        window?.isHidden = true
        window?.rootViewController = nil
        window?.windowScene = nil
        window = nil
        makeRoot = nil
        if let scene, Self.presenters[ObjectIdentifier(scene)] === self {
            Self.presenters[ObjectIdentifier(scene)] = nil
        }
    }
}
#endif
