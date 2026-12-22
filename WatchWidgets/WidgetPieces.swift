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
