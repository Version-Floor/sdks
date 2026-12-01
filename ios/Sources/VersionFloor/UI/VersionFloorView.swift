#if canImport(UIKit)
import SwiftUI
import UIKit

/// Draws the screen of the current decision, if any. Shared by the gate and the presenter.
struct VersionFloorOverlay: View {
    @ObservedObject var model: PresentationModel
    let theme: VersionFloorTheme
    let forceUpdate: VersionFloorScreenBuilder?
    let softUpdate: VersionFloorScreenBuilder?
    let maintenance: VersionFloorScreenBuilder?

    var body: some View {
        let decision = model.decision
        let actions = model.actions
        switch model.screen {
        case .none:
            EmptyView()
        case .forceUpdate:
            if let custom = forceUpdate {
                custom(decision, actions)
            } else {
                ForceUpdateScreen(decision: decision, actions: actions, theme: theme)
            }
        case .maintenance:
            if let custom = maintenance {
                custom(decision, actions)
            } else {
                MaintenanceScreen(decision: decision, actions: actions, theme: theme)
            }
        case .softUpdate:
            if let custom = softUpdate {
                custom(decision, actions)
            } else {
                SoftUpdateCard(decision: decision, actions: actions, theme: theme)
            }
        }
    }
}

/// Wraps host content and draws the force update, maintenance and soft update screens over it.
public struct VersionFloorView<Content: View>: View {
    @StateObject private var model: PresentationModel
    @SwiftUI.Environment(\.scenePhase) private var scenePhase
    private let content: Content
    private let theme: VersionFloorTheme
    private let forceUpdate: VersionFloorScreenBuilder?
    private let softUpdate: VersionFloorScreenBuilder?
    private let maintenance: VersionFloorScreenBuilder?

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
        self.theme = theme
        self.forceUpdate = forceUpdate
        self.softUpdate = softUpdate
        self.maintenance = maintenance
        self.content = content
    }

    /// The wrapped content with the screens drawn over it.
    public var body: some View {
        ZStack {
            if model.isHolding {
                Color(UIColor.systemBackground).ignoresSafeArea()
            } else {
                let inert = model.screen != .none
                ZStack {
                    content
                        .allowsHitTesting(!inert)
                        .disabled(model.screen.isBlocking)
                        .accessibilityHidden(inert)
                    VersionFloorOverlay(
                        model: model, theme: theme, forceUpdate: forceUpdate, softUpdate: softUpdate,
                        maintenance: maintenance)
                }
            }
        }
        .onAppear { model.start() }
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
