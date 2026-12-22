import Extensions
import Models
import SwiftUI
import WatchKitchen
import WatchUI
import WidgetKit

/// The next three things to eat, side by side.
struct NextThreeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: WidgetKind.nextThree,
            provider: KitchenTimeline { $0.useSoonDates })
        { entry in
            NextThreeView(entry: entry)
                .widgetURL(KitchenLink.today.url)
        }
        .configurationDisplayName("Next three")
        .description("The next three things to eat.")
        .supportedFamilies([.accessoryRectangular])
        .contentMarginsDisabled()
    }
}

private struct NextThreeView: View {
    let entry: KitchenEntry

    var body: some View {
        if entry.kitchen.inventory.isEmpty {
            NothingLeftView(kitchen: entry.kitchen, family: .accessoryRectangular)
        } else {
            VStack(spacing: 2) {
                BrandLine()
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(entry.kitchen.inventory.prefix(3)) { item in
                        let left = item.expiryDate.time(.until, from: entry.date)
                        VStack(spacing: 1) {
                            WidgetPicture(icon: item.product.category.icon)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            Text(left.plainLabel)
                                .font(.system(.footnote, design: .rounded, weight: .bold))
                                .foregroundStyle(item.consumptionUrgency(on: entry.date).watchColor)
                                .widgetAccentable()
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(item.product.displayName), \(left.spoken)")
                    }
                }
            }
            .cardMargins()
            .containerBackground(for: .widget) {
                CardBackground(colors: [Color(watch: 0x25506F), Color(watch: 0x13293B)])
            }
        }
    }
}
