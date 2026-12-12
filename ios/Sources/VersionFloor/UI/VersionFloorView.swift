#if canImport(UIKit)
import SwiftUI
import UIKit

/// Theme and screen builders in one reference, so the views carry a single stored pointer.
final class ScreenConfig {
    let theme: VersionFloorTheme
    let forceUpdate: VersionFloorScreenBuilder?
    let softUpdate: VersionFloorScreenBuilder?
    let maintenance: VersionFloorScreenBuilder?

    init(
        theme: VersionFloorTheme, forceUpdate: VersionFloorScreenBuilder?, softUpdate: VersionFloorScreenBuilder?,
        maintenance: VersionFloorScreenBuilder?
    ) {
        self.theme = theme
        self.forceUpdate = forceUpdate
        self.softUpdate = softUpdate
        self.maintenance = maintenance
    }
}

/// Draws the screen of the current decision, if any. Shared by the gate and the presenter.
struct VersionFloorOverlay: View {
    @ObservedObject var model: PresentationModel
    let config: ScreenConfig

    init(
        model: PresentationModel, theme: VersionFloorTheme, forceUpdate: VersionFloorScreenBuilder?,
        softUpdate: VersionFloorScreenBuilder?, maintenance: VersionFloorScreenBuilder?
    ) {
        self.init(
            model: model,
            config: ScreenConfig(
                theme: theme, forceUpdate: forceUpdate, softUpdate: softUpdate, maintenance: maintenance))
    }

    init(model: PresentationModel, config: ScreenConfig) {
        self.model = model
        self.config = config
    }

    var body: some View {
        let decision = model.decision
        let actions = model.actions
        switch model.screen {
        case .none:
            EmptyView()
        case .forceUpdate:
            if let custom = config.forceUpdate {
                custom(decision, actions)
            } else {
                ForceUpdateScreen(context: ScreenContext(decision, actions, config.theme))
            }
        case .maintenance:
            if let custom = config.maintenance {
                custom(decision, actions)
            } else {
                MaintenanceScreen(context: ScreenContext(decision, actions, config.theme))
            }
        case .softUpdate:
            if let custom = config.softUpdate {
                custom(decision, actions)
            } else {
                SoftUpdateCard(context: ScreenContext(decision, actions, config.theme))
            }
        }
    }
}

/// Wraps host content and draws the force update, maintenance and soft update screens over it.
public struct VersionFloorView<Content: View>: View {
    @StateObject private var model: PresentationModel
    @SwiftUI.Environment(\.scenePhase) private var scenePhase
    private let content: Content
    private let config: ScreenConfig

    /// Wraps `content` and draws the default or custom screens over it, driven by `VersionFloor.shared`.
    public init(
        theme: VersionFloorTheme = VersionFloorTheme(),
        forceUpdate: VersionFloorScreenBuilder? = nil,
        softUpdate: VersionFloorScreenBuilder? = nil,
        maintenance: VersionFloorScreenBuilder? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            model: PresentationModel(engine: VersionFloor.shared, hold: VersionFloor.shared.holdUntilFirstDecision),
            theme: theme, forceUpdate: forceUpdate, softUpdate: softUpdate, maintenance: maintenance,
            content: content())
    }

    init(
        model: @autoclosure @escaping () -> PresentationModel, theme: VersionFloorTheme,
        forceUpdate: VersionFloorScreenBuilder?, softUpdate: VersionFloorScreenBuilder?,
        maintenance: VersionFloorScreenBuilder?, content: Content
    ) {
        _model = StateObject(wrappedValue: model())
        config = ScreenConfig(
            theme: theme, forceUpdate: forceUpdate, softUpdate: softUpdate, maintenance: maintenance)
        self.content = content
    }

    /// The wrapped content with the screens drawn over it.
    public var body: some View {
        ZStack {
            if model.isHolding {
                Color(UIColor.systemBackground).ignoresSafeArea()
            } else {
                let inert = model.screen != .none
                // The host is not disabled: a sheet or cover the host has open keeps working and can be closed.
                ZStack {
                    content
                        .allowsHitTesting(!inert)
                        .accessibilityHidden(inert)
                    VersionFloorOverlay(model: model, config: config)
                }
            }
        }
        .onAppear {
            model.onBlockingScreen = { endHostEditing() }
            model.start()
            if model.screen.isBlocking { endHostEditing() }
        }
        .onDisappear { model.stop() }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active: model.sceneDidActivate()
            case .background: model.setForeground(false)
            default: break
            }
        }
    }
}

/// Takes keyboard focus from the host while a blocking screen is up.
@MainActor func endHostEditing() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// Resigns only text input responders, so the hosting view keeps its own first responder state.
@MainActor func resignTextInput(in windows: [UIWindow]) {
    func visit(_ view: UIView) {
        if view.isFirstResponder, view is UIKeyInput {
            view.resignFirstResponder()
            return
        }
        view.subviews.forEach(visit)
    }
    for window in windows { visit(window) }
}

extension View {
    /// Draws the force update, maintenance and soft update screens over this view.
    public func versionFloor(
        theme: VersionFloorTheme = VersionFloorTheme(),
        forceUpdate: VersionFloorScreenBuilder? = nil,
        softUpdate: VersionFloorScreenBuilder? = nil,
        maintenance: VersionFloorScreenBuilder? = nil
    ) -> some View {
        VersionFloorView(theme: theme, forceUpdate: forceUpdate, softUpdate: softUpdate, maintenance: maintenance) {
            self
        }
    }
}
#endif
