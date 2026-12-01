#if canImport(UIKit)
import SwiftUI

private let minTarget: CGFloat = 44

/// Filled or plain button, at least 44 pt high.
struct VFButton: View {
    let label: String
    let theme: VersionFloorTheme
    var primary = true
    let action: () -> Void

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

/// Full-screen scrollable frame shared by the force update and maintenance screens.
struct VFFrame<Children: View>: View {
    let theme: VersionFloorTheme
    let title: String
    @ViewBuilder let children: Children

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if let logo = theme.logo {
                        logo.padding(.bottom, 24).accessibilityHidden(true)
                    }
                    Text(title)
                        .font(theme.title).foregroundColor(theme.text)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    children
                }
                .frame(maxWidth: 480)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

struct VFMessage: View {
    let text: String
    let theme: VersionFloorTheme

    var body: some View {
        Text(text)
            .font(theme.message).foregroundColor(theme.text)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 16)
    }
}

/// Default force update screen: not dismissible, one primary button.
struct ForceUpdateScreen: View {
    let decision: Decision
    let actions: VersionFloorActions
    let theme: VersionFloorTheme
    @State private var failed = false

    var body: some View {
        if let update = decision.update {
            VFFrame(theme: theme, title: update.title) {
                VFMessage(text: update.message, theme: theme)
                VFButton(label: update.primaryLabel ?? update.title, theme: theme) {
                    Task { failed = await actions.openStore() == false }
                }
                .padding(.top, 32)
                if failed {
                    Text(update.storeURL.absoluteString)
                        .font(theme.message).foregroundColor(theme.text)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .padding(.top, 16)
                }
            }
        }
    }
}

/// Default maintenance screen: not dismissible, optional end time and link.
struct MaintenanceScreen: View {
    let decision: Decision
    let actions: VersionFloorActions
    let theme: VersionFloorTheme

    var body: some View {
        if let maintenance = decision.maintenance {
            VFFrame(theme: theme, title: maintenance.title) {
                VFMessage(text: maintenance.message, theme: theme)
                if let endsAt = maintenance.endsAt {
                    Text(formatMaintenanceEnd(endsAt))
                        .font(theme.message).foregroundColor(theme.text)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16)
                }
                if let link = maintenance.link {
                    VFButton(label: link.label, theme: theme) {
                        Task { await actions.openMaintenanceLink() }
                    }
                    .padding(.top, 32)
                }
            }
        }
    }
}

/// Default soft update card, drawn over a dimmed background.
struct SoftUpdateCard: View {
    let decision: Decision
    let actions: VersionFloorActions
    let theme: VersionFloorTheme

    var body: some View {
        if let update = decision.update {
            ZStack {
                Color.black.opacity(0.54).ignoresSafeArea()
                GeometryReader { proxy in
                    ScrollView {
                        card(update)
                            .frame(maxWidth: 400)
                            .padding(24)
                            .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                    }
                }
            }
        }
    }

    private func card(_ update: UpdateInfo) -> some View {
        VStack(spacing: 0) {
            if let logo = theme.logo {
                logo.padding(.bottom, 16).accessibilityHidden(true)
            }
            Text(update.title)
                .font(theme.title).foregroundColor(theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Text(update.message)
                .font(theme.message).foregroundColor(theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 12)
            VFButton(label: update.primaryLabel ?? update.title, theme: theme) {
                Task { await actions.openStore() }
            }
            .padding(.top, 24)
            if let secondary = update.secondaryLabel {
                VFButton(label: secondary, theme: theme, primary: false) {
                    Task { await actions.dismissSoftUpdate() }
                }
                .padding(.top, 8)
            }
        }
        .padding(24)
        .background(theme.background)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(radius: 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(update.title)
        .accessibilityAddTraits(.isModal)
    }
}
#endif
