import Models
import SwiftUI

/// The full-screen layout shared by an item and the shop: a picture and a number, a name, then buttons.
///
/// The name gets whatever is left between the picture and the buttons, so however long it is, neither of them moves.
struct HeroCanvas<Detail: View, Picture: View, Side: View, Buttons: View>: View {
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    let name: String
    let detail: Detail
    var showFullName: (() -> Void)?
    @ViewBuilder var picture: Picture
    @ViewBuilder var side: Side
    @ViewBuilder var buttons: Buttons

    var body: some View {
        GeometryReader { screen in
            let unit = screen.size.width / WatchScale.designWidth

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    picture
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    side
                        .frame(width: 88 * unit)
                }
                .padding(.leading, 14 * unit)
                .padding(.trailing, 20 * unit)
                .frame(maxHeight: 88 * unit)

                Spacer(minLength: 2).layoutPriority(-1)

                Button { showFullName?() } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        RisingWords(words: name) { HeroName(name: name, unit: unit) }
                        detail
                            .font(.system(size: max(14 * unit, 12), design: .rounded))
                            .foregroundStyle(Color.watchSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .allowsHitTesting(showFullName != nil)
                .accessibilityHint(showFullName == nil ? "" : "Shows the full name")
                .padding(.horizontal, 23 * unit)
                .layoutPriority(1)

                Spacer(minLength: 2).layoutPriority(-1)

                ButtonRow(unit: unit) { buttons }
                    .opacity(isLuminanceReduced ? 0 : 1)
            }
            .padding(.top, 52 * unit)
        }
        .ignoresSafeArea()
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// One line at full size if it fits, otherwise two smaller ones.
private struct HeroName: View {
    let name: String
    let unit: CGFloat

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(name)
                .font(.system(size: 20 * unit, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .fixedSize()
            Text(name)
                .font(.system(size: 15.5 * unit, weight: .semibold, design: .rounded))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .truncationMode(.tail)
        }
        .foregroundStyle(.white)
        .accessibilityLabel(name)
    }
}

/// "Tesco • 2 pints", with a place in front or a count at the end.
struct HeroDetail: View {
    var place: StorageLocation?
    let text: String
    var trailing: String?
    var trailingColor: Color = .white
    var predictedUse: Int?

    var body: some View {
        HStack(spacing: 4) {
            if let place {
                Image(systemName: place.icon)
                    .imageScale(.small)
                    .foregroundStyle(place.watchColor)
                    .accessibilityLabel(place.rawValue)
            }
            RisingWords(words: text) { Text(text).lineLimit(1) }
            if let trailing {
                Spacer(minLength: 4)
                Text(trailing)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(trailingColor)
                    .contentTransition(.numericText())
                    .fixedSize()
            }
            if let predictedUse {
                Spacer(minLength: 4)
                PredictedUse(percentage: predictedUse)
            }
        }
    }
}

/// New words rise into place as the old ones leave.
///
/// A container rather than a modifier: a modifier's content is shared, so the words on their way out would change too.
private struct RisingWords<Words: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let words: String
    @ViewBuilder let content: Words

    var body: some View {
        let travel: CGFloat = reduceMotion ? 0 : 10

        ZStack(alignment: .leading) {
            content
                .id(words)
                .transition(.asymmetric(
                    insertion: .offset(y: travel).combined(with: .opacity)
                        .animation(.smooth(duration: 0.35).delay(0.08)),
                    removal: .offset(y: -travel).combined(with: .opacity)
                        .animation(.easeOut(duration: 0.14))))
        }
    }
}
