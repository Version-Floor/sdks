#if canImport(UIKit)
import SwiftUI

private let minTarget: CGFloat = 44

/// What one default screen needs, in a single reference so the views stay small.
final class ScreenContext {
    let decision: Decision
    let actions: VersionFloorActions
    let theme: VersionFloorTheme

    init(_ decision: Decision, _ actions: VersionFloorActions, _ theme: VersionFloorTheme) {
        self.decision = decision
        self.actions = actions
        self.theme = theme
    }
}

/// Filled or plain button, at least 44 pt high.
struct VFButton: View {
    let label: String
    let context: ScreenContext
    var primary = true
    let action: () -> Void

    private var theme: VersionFloorTheme { context.theme }

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(theme.button)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: minTarget)
                .padding(.horizontal, 16)
                .foregroundColor(primary ? theme.onAccent : theme.accent)
                .background(primary ? theme.accent : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

private struct CardHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Dim scrim with a centered card shared by all three screens. The scrim swallows taps, long content scrolls inside the card.
struct VFDialog<Children: View>: View {
    let context: ScreenContext
    let title: String
    @ViewBuilder let children: Children
    @State private var contentHeight: CGFloat = 0

    private var theme: VersionFloorTheme { context.theme }

    var body: some View {
        ZStack {
            Color.black.opacity(0.54).ignoresSafeArea().accessibilityHidden(true)
            GeometryReader { proxy in
                let limit = max(proxy.size.height - 48, 0)
                ScrollView {
                    content.background(
                        GeometryReader { Color.clear.preference(key: CardHeight.self, value: $0.size.height) })
                }
                .frame(maxWidth: 400)
                .frame(height: contentHeight > 0 ? min(contentHeight, limit) : limit)
                .background(theme.background)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(radius: 12)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onPreferenceChange(CardHeight.self) { contentHeight = $0 }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isModal)
    }

    private var content: some View {
        VStack(spacing: 0) {
            if let logo = theme.logo {
                logo.padding(.bottom, 16).accessibilityHidden(true)
            }
            Text(title)
                .font(theme.title).foregroundColor(theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            children
        }
        .padding(24)
    }
}

struct VFMessage: View {
    let text: String
    let context: ScreenContext

    private var theme: VersionFloorTheme { context.theme }

    var body: some View {
        Text(text)
            .font(theme.message).foregroundColor(theme.text)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
    }
}

/// Default force update screen: a dialog over the app, not dismissible, one primary button.
struct ForceUpdateScreen: View {
    let context: ScreenContext

    private var decision: Decision { context.decision }
    private var actions: VersionFloorActions { context.actions }
    private var theme: VersionFloorTheme { context.theme }
    @State private var failed = false

    var body: some View {
        if let update = decision.update {
            VFDialog(context: context, title: update.title) {
                VFMessage(text: update.message, context: context)
                VFButton(label: update.primaryLabel ?? update.title, context: context) {
                    Task { failed = await actions.openStore() == false }
                }
                .padding(.top, 24)
                if failed {
                    Text(update.storeURL.absoluteString)
                        .font(theme.message).foregroundColor(theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(.top, 12)
                }
            }
        }
    }
}

/// Default maintenance screen: a dialog over the app, not dismissible, optional end time and link.
struct MaintenanceScreen: View {
    let context: ScreenContext

    private var decision: Decision { context.decision }
    private var actions: VersionFloorActions { context.actions }

    var body: some View {
        if let maintenance = decision.maintenance {
            VFDialog(context: context, title: maintenance.title) {
                VFMessage(text: maintenance.message, context: context)
                if let endsAt = maintenance.endsAt {
                    VFMessage(text: formatMaintenanceEnd(endsAt), context: context)
                }
                if let link = maintenance.link {
                    VFButton(label: link.label, context: context) {
                        Task { await actions.openMaintenanceLink() }
                    }
                    .padding(.top, 24)
                }
            }
        }
    }
}

/// Default soft update dialog over the app.
struct SoftUpdateCard: View {
    let context: ScreenContext

    private var decision: Decision { context.decision }
    private var actions: VersionFloorActions { context.actions }

    var body: some View {
        if let update = decision.update {
            VFDialog(context: context, title: update.title) {
                VFMessage(text: update.message, context: context)
                VFButton(label: update.primaryLabel ?? update.title, context: context) {
                    Task { await actions.openStore() }
                }
                .padding(.top, 24)
                if let secondary = update.secondaryLabel {
                    VFButton(label: secondary, context: context, primary: false) {
                        Task { await actions.dismissSoftUpdate() }
                    }
                    .padding(.top, 8)
                }
            }
        }
    }
}
#endif
