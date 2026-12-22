import SwiftUI

public extension Font {
    /// The KeepFresh display face, registered from `DesignSystem`.
    static func shrikhand(_ size: CGFloat) -> Font {
        .custom("Shrikhand-Regular", fixedSize: size)
    }
}

/// Text set at a size drawn for a 46mm watch, which still grows and shrinks with the wearer's text size.
private struct WatchFont: ViewModifier {
    @ScaledMetric private var scale: CGFloat = 1
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        content.font(.system(size: size * scale, weight: weight, design: .rounded))
    }
}

extension View {
    func watchFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        modifier(WatchFont(size: size, weight: weight))
    }
}
