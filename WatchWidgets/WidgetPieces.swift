import SwiftUI
import WatchKitchen
import WatchUI
import WidgetKit

/// Artwork the watch app has already saved. Widgets can't wait for the network.
struct WidgetPicture: View {
    @Environment(\.widgetFamily) private var family

    let icon: String?

    var body: some View {
        if let icon, let image = GroceryPictures.saved(icon, in: KitchenFile.shared().folder, maxPixels: family.maxPicturePixels) {
            Image(decorative: image, scale: 2)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .scaledToFit()
        } else {
            Image(systemName: icon == nil ? "bag" : "fork.knife")
                .resizable()
                .scaledToFit()
                .fontWeight(.light)
                .scaleEffect(0.6)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }
}

private extension WidgetFamily {
    /// watchOS leaves the whole widget blank if one picture has more pixels than about 1.4 times the widget's own.
    var maxPicturePixels: Int {
        self == .accessoryRectangular ? 128 : 72
    }
}

struct AvocadoMark: View {
    var image = Image.avocadoSmall

    var body: some View {
        image
            .resizable()
            .widgetAccentedRenderingMode(.fullColor)
            .scaledToFit()
            .accessibilityHidden(true)
    }
}

struct BrandLine: View {
    /// For cards that share their width with a button.
    var isCompact = false

    private var markSize: CGFloat { isCompact ? 12 : 14 }

    private var font: Font {
        isCompact
            ? .system(size: 12, weight: .semibold, design: .rounded)
            : .system(.caption2, design: .rounded, weight: .semibold)
    }

    var body: some View {
        HStack(spacing: isCompact ? 3 : 4) {
            AvocadoMark().frame(width: markSize, height: markSize)
            Text("KeepFresh")
                .font(font)
                .foregroundStyle(Color(watch: 0xD9E3EE))
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// The system's own margins leave too little height for pictures, so only the sides keep them.
    func cardMargins(vertical: CGFloat = 5) -> some View {
        modifier(CardMargins(vertical: vertical))
    }
}

private struct CardMargins: ViewModifier {
    @Environment(\.widgetContentMargins) private var margins

    let vertical: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(.leading, margins.leading)
            .padding(.trailing, margins.trailing)
            .padding(.top, min(margins.top, vertical))
            .padding(.bottom, min(margins.bottom, vertical))
    }
}

/// A card's colour in the Smart Stack, with time left or the shop's progress round its edge.
struct CardBackground: View {
    let colors: [Color]
    var edge: (progress: Double, color: Color)?

    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            if let edge { CardEdge(progress: edge.progress, color: edge.color) }
        }
    }
}

struct AllUsedUpCard: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        HStack(spacing: 10) {
            AvocadoMark(image: .avocadoMedium).frame(maxWidth: 54, maxHeight: 54)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.watchGood)
                Text(message)
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .cardMargins()
    }
}
