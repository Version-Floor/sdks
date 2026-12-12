#if canImport(UIKit)
import SwiftUI
import UIKit

/// Look of the default screens. Every value left nil follows the host environment.
public struct VersionFloorTheme: Sendable {
    /// Image shown above the title.
    public var logo: Image?
    /// Screen background.
    public var backgroundColor: Color?
    /// Title and message color.
    public var textColor: Color?
    /// Primary button background and link color.
    public var accentColor: Color?
    /// Text color on the accent color.
    public var onAccentColor: Color?
    /// Title font.
    public var titleFont: Font?
    /// Message font.
    public var messageFont: Font?
    /// Button label font.
    public var buttonFont: Font?

    /// Creates a theme; every value left nil follows the host environment.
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
