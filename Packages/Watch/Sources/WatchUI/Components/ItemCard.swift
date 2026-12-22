import Extensions
import Models
import SwiftUI
import WidgetKit

/// Something to use soon in the Smart Stack, big enough to read at a glance.
public struct ItemCard<Picture: View>: View {
    private let name: String
    private let left: RelativeTime
    private let color: Color
    private let picture: Picture

    public init(name: String, left: RelativeTime, color: Color, @ViewBuilder picture: () -> Picture) {
        self.name = name
        self.left = left
        self.color = color
        self.picture = picture()
    }

    public var body: some View {
        HStack(spacing: 8) {
            picture.frame(maxWidth: 65, maxHeight: 65)

            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                TimeLeftLabel(left, numberSize: 24)
                    .foregroundStyle(color)
                    .widgetAccentable()
                    .layoutPriority(1)

                ViewThatFits(in: .vertical) {
                    BrandLine()
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// "2 days left", with the number big enough to read at a glance.
struct TimeLeftLabel: View {
    private let left: RelativeTime
    private let numberSize: CGFloat

    init(_ left: RelativeTime, numberSize: CGFloat) {
        self.left = left
        self.numberSize = numberSize
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if left.amount == 0 {
                Text("Today").font(.shrikhand(numberSize * 0.875))
            } else {
                Text(abs(left.amount), format: .number).font(.shrikhand(numberSize))
                Text(left.caption).font(.system(.subheadline, design: .rounded, weight: .semibold))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// A card's colour, with time left or the shop's progress round its edge.
public struct CardBackground: View {
    private let colors: [Color]
    private let edge: CardEdge?

    public init(colors: [Color], edge: CardEdge? = nil) {
        self.colors = colors
        self.edge = edge
    }

    public var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            edge
        }
    }
}

public struct AvocadoMark: View {
    private let image: Image

    public init(image: Image = .avocadoSmall) {
        self.image = image
    }

    public var body: some View {
        image
            .resizable()
            .widgetAccentedRenderingMode(.fullColor)
            .scaledToFit()
            .accessibilityHidden(true)
    }
}

public struct BrandLine: View {
    private let isCompact: Bool

    private var markSize: CGFloat { isCompact ? 12 : 14 }

    private var font: Font {
        isCompact
            ? .system(size: 12, weight: .semibold, design: .rounded)
            : .system(.caption2, design: .rounded, weight: .semibold)
    }

    /// `isCompact` is for cards that share their width with a button.
    public init(isCompact: Bool = false) {
        self.isCompact = isCompact
    }

    public var body: some View {
        HStack(spacing: isCompact ? 3 : 4) {
            AvocadoMark().frame(width: markSize, height: markSize)
            Text("KeepFresh")
                .font(font)
                .foregroundStyle(Color(watch: 0xD9E3EE))
        }
        .accessibilityHidden(true)
    }
}

public extension ConsumptionUrgency {
    var cardColors: [Color] {
        switch self {
        case .critical: [Color(watch: 0x5A2A22), Color(watch: 0x241412)]
        case .attention: [Color(watch: 0x54431F), Color(watch: 0x221C10)]
        case .good: [Color(watch: 0x25472E), Color(watch: 0x122117)]
        }
    }
}

public extension [Color] {
    /// For cards that aren't about how long something has left.
    static let plainCard = [Color(watch: 0x243140), Color(watch: 0x151D26)]
}
