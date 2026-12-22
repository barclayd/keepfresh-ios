import Extensions
import Models
import SwiftUI
import WidgetKit

/// Something to use soon, big enough to read at a glance. Shared by the Smart Stack and notifications.
public struct ItemCard<Picture: View>: View {
    private let name: String
    private let nameLines: Int
    private let left: RelativeTime
    private let color: Color
    private let numberSize: CGFloat
    private let pictureSize: CGFloat
    private let isBranded: Bool
    private let picture: Picture

    /// Leave out the branding where the app's icon is already on screen.
    public init(
        name: String,
        nameLines: Int = 2,
        left: RelativeTime,
        color: Color,
        numberSize: CGFloat = 24,
        pictureSize: CGFloat = 65,
        isBranded: Bool = true,
        @ViewBuilder picture: () -> Picture)
    {
        self.name = name
        self.nameLines = nameLines
        self.left = left
        self.color = color
        self.numberSize = numberSize
        self.pictureSize = pictureSize
        self.isBranded = isBranded
        self.picture = picture()
    }

    public var body: some View {
        HStack(spacing: 8) {
            picture.frame(maxWidth: pictureSize, maxHeight: pictureSize)

            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .lineLimit(nameLines)
                    .minimumScaleFactor(0.8)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if left.amount == 0 {
                        Text("Today").font(.shrikhand(numberSize * 0.875))
                    } else {
                        Text(abs(left.amount), format: .number).font(.shrikhand(numberSize))
                        Text(left.caption).font(.system(.subheadline, design: .rounded, weight: .semibold))
                    }
                }
                .foregroundStyle(color)
                .widgetAccentable()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)

                if isBranded {
                    ViewThatFits(in: .vertical) {
                        BrandLine()
                        EmptyView()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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
