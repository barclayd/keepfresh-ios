import SwiftUI

/// A slim button that's still 44 points tall to the finger.
struct PillButtonStyle: ButtonStyle {
    static let height: CGFloat = 35
    static let touchHeight: CGFloat = 44

    var background: Color = .watchButton
    var foreground: Color = .white
    var fillsWidth = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .watchFont(15, .bold)
            .labelStyle(PillLabelStyle())
            .foregroundStyle(foreground)
            .padding(.horizontal, 10.scaled)
            .frame(minWidth: 35, maxWidth: fillsWidth ? .infinity : nil)
            .frame(height: Self.height.scaled)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .background(background, in: .capsule)
            .overlay {
                if background == .watchButton {
                    Capsule().strokeBorder(Color.watchHairline, lineWidth: 1)
                }
            }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .padding(.vertical, (Self.touchHeight - Self.height) / 2)
            .contentShape(.rect)
    }
}

/// Small watches drop the icon so the word is never cut short.
private struct PillLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) {
                configuration.icon.imageScale(.small)
                configuration.title
            }
            configuration.title
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }
    static var pillDone: PillButtonStyle { PillButtonStyle(background: .watchDone, foreground: .watchDoneText) }
    static var pillDiscard: PillButtonStyle { PillButtonStyle(background: .watchDiscard, foreground: .watchDiscardText) }
    static var pillOpen: PillButtonStyle { PillButtonStyle(background: .watchOpen, foreground: .watchOpenText) }
    static var pillBlue: PillButtonStyle { PillButtonStyle(background: .watchBlue) }
}
