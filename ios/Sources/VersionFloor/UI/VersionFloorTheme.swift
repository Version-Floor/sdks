#if canImport(UIKit)
import SwiftUI
import UIKit

/// Look of the default screens. Every value left nil follows the host environment.
public struct VersionFloorTheme {
    public var logo: Image?
    public var backgroundColor: Color?
    public var textColor: Color?
    public var accentColor: Color?
    public var onAccentColor: Color?
    public var titleFont: Font?
    public var messageFont: Font?
    public var buttonFont: Font?

    public init(
        logo: Image? = nil, backgroundColor: Color? = nil, textColor: Color? = nil,
        accentColor: Color? = nil, onAccentColor: Color? = nil, titleFont: Font? = nil,
        messageFont: Font? = nil, buttonFont: Font? = nil
    ) {
        self.logo = logo
        self.backgroundColor = backgroundColor
        self.textColor = textColor
        self.accentColor = accentColor
        self.onAccentColor = onAccentColor
        self.titleFont = titleFont
        self.messageFont = messageFont
        self.buttonFont = buttonFont
    }

    var background: Color { backgroundColor ?? Color(UIColor.systemBackground) }
    var text: Color { textColor ?? .primary }
    var accent: Color { accentColor ?? .accentColor }
    var onAccent: Color { onAccentColor ?? .white }
    var title: Font { titleFont ?? .title2.weight(.semibold) }
    var message: Font { messageFont ?? .body }
    var button: Font { buttonFont ?? .headline }
}

/// Replaces a default screen. Wrap the view in `AnyView`.
public typealias VersionFloorScreenBuilder = @MainActor (Decision, VersionFloorActions) -> AnyView
#endif
