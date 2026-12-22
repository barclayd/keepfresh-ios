import SwiftUI
import WatchKitchen
import WatchUI
import WidgetKit

/// Artwork the watch app has already saved. Widgets can't wait for the network.
struct WidgetPicture: View {
    let icon: String?

    var body: some View {
        if let icon, let image = GroceryPictures.saved(icon, in: KitchenFile.shared().folder) {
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

struct AvocadoMark: View {
    var body: some View {
        Image.avocado
            .resizable()
            .widgetAccentedRenderingMode(.fullColor)
            .scaledToFit()
            .accessibilityHidden(true)
    }
}

struct BrandLine: View {
    var body: some View {
        HStack(spacing: 4) {
            AvocadoMark().frame(width: 11, height: 11)
            Text("KeepFresh")
                .font(.system(.caption2, design: .rounded, weight: .semibold))
                .foregroundStyle(Color(watch: 0xD9E3EE))
        }
        .accessibilityHidden(true)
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
            AvocadoMark().frame(maxWidth: 44, maxHeight: 44)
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
    }
}
