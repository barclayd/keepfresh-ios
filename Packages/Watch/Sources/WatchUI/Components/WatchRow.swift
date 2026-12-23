import Models
import SwiftUI

/// A picture, a name of up to three lines, a line about it, and something at the end that never gives up its space.
///
/// Where a small watch or large text would leave the name too narrow, the picture moves down beside the detail, or
/// shrinks if there is no detail.
struct WatchRow<Detail: View, Accessory: View>: View {
    @ScaledMetric private var textScale: CGFloat = 1

    let icon: String?
    let name: String
    @ViewBuilder var detail: Detail
    @ViewBuilder var accessory: Accessory

    /// Below this many points of screen for each step of text size, one real product name in ten has a word that
    /// won't fit beside the picture.
    private var isNarrow: Bool { WatchScale.screenWidth / textScale < 180 }

    var body: some View {
        Group(subviews: detail) { detail in
            row(detail: detail)
        }
    }

    private func row(detail: SubviewsCollection) -> some View {
        let isPictureBelow = isNarrow && !detail.isEmpty
        let pictureSize: CGFloat = isNarrow ? 20 : 32

        return HStack(spacing: 6) {
            if !isPictureBelow {
                GroceryPicture(icon)
                    .frame(width: pictureSize, height: pictureSize)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .watchFont(15, .semibold)
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
                    .truncationMode(.tail)
                    .foregroundStyle(.white)
                if !detail.isEmpty {
                    HStack(spacing: 4) {
                        if isPictureBelow {
                            GroceryPicture(icon)
                                .frame(width: 18, height: 18)
                        }
                        detail
                            .watchFont(13)
                            .lineLimit(1)
                            .foregroundStyle(Color.watchSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            accessory
                .layoutPriority(1)
        }
        .padding(.leading, isNarrow ? 10 : 6)
        .padding(.trailing, 8)
        .padding(.vertical, 5)
        .frame(minHeight: 46)
    }
}

/// A place's symbol in its own colour, then some words.
struct PlaceLabel: View {
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    let place: StorageLocation
    var text: String?

    var body: some View {
        HStack(spacing: 4) {
            if !isLuminanceReduced {
                Image(systemName: place.icon)
                    .imageScale(.small)
                    .foregroundStyle(place.watchColor)
                    .accessibilityHidden(text != nil)
            }
            Text(text ?? place.rawValue)
        }
    }
}

extension View {
    /// The rounded card behind each row. It goes away when the watch dims, to leave fewer pixels lit.
    func watchRowBackground(_ color: Color = .watchRow) -> some View {
        modifier(WatchRowBackground(color: color))
    }
}

private struct WatchRowBackground: ViewModifier {
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    let color: Color

    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets())
            .listRowBackground(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isLuminanceReduced ? .clear : color))
    }
}

/// For rows outside a `List`, which look the same.
struct CardButtonStyle: ButtonStyle {
    var color: Color = .watchRow

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(color, in: .rect(cornerRadius: 18, style: .continuous))
            .contentShape(.rect(cornerRadius: 18, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
