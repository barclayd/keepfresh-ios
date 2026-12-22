import AppIntents
import Models
import SwiftUI
import WatchKitchen
import WatchUI
import WidgetKit

/// What's left to buy, or the next thing to pick up once a shop is under way.
struct ShoppingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: WidgetKind.shopping,
            provider: KitchenTimeline { $0.shoppingNowDates })
        { entry in
            ShoppingView(entry: entry)
        }
        .configurationDisplayName("Shopping")
        .description("What's left to buy. Tick things off while you shop.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryCorner, .accessoryInline])
        .contentMarginsDisabled()
    }
}

/// Joins the Smart Stack by itself during a shop, for anyone who hasn't added the shopping widget.
struct ShoppingNowWidget: Widget {
    var body: some WidgetConfiguration {
        RelevanceConfiguration(kind: WidgetKind.shoppingNow, provider: ShoppingNowProvider()) { entry in
            ShoppingView(entry: entry)
        }
        .configurationDisplayName("Shopping now")
        .description("The next thing to pick up while you shop.")
        .associatedKind(WidgetKind.shopping)
        .contentMarginsDisabled()
    }
}

struct ShoppingNowIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Shopping now"
}

struct ShoppingNowProvider: RelevanceEntriesProvider {
    func relevance() async -> WidgetRelevance<ShoppingNowIntent> {
        WidgetRelevance(KitchenFile.shared().load().shoppingNowDates.map {
            WidgetRelevanceAttribute(configuration: ShoppingNowIntent(), context: .date(interval: $0, kind: .default))
        })
    }

    func entry(configuration _: ShoppingNowIntent, context _: Context) async throws -> KitchenEntry {
        .now()
    }

    func placeholder(context _: Context) -> KitchenEntry {
        KitchenEntry(date: Date(), kitchen: Kitchen())
    }
}

private struct ShoppingView: View {
    @Environment(\.widgetFamily) private var family

    let entry: KitchenEntry

    var body: some View {
        let kitchen = entry.kitchen
        let count = kitchen.leftToBuy.count

        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    BlueCircle()
                    VStack(spacing: -1) {
                        Image(systemName: "cart").font(.system(size: 14, weight: .semibold))
                        Text(count, format: .number)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(.white)
                    .widgetAccentable()
                }
                .containerBackground(.clear, for: .widget)
            case .accessoryCorner:
                Image(systemName: "cart")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.watchFridge)
                    .widgetLabel {
                        Text("\(count) to buy").foregroundStyle(Color.watchFridge)
                    }
                    .containerBackground(.clear, for: .widget)
            case .accessoryInline:
                Label("\(count) to buy", systemImage: "cart").containerBackground(.clear, for: .widget)
            default:
                card
            }
        }
        .widgetURL(KitchenLink.shop.url)
    }

    @ViewBuilder
    private var card: some View {
        if entry.kitchen.isShopping(on: entry.date), let next = entry.kitchen.nextToBuy() {
            NextToBuyCard(item: next, kitchen: entry.kitchen)
        } else if entry.kitchen.leftToBuy.isEmpty {
            let hasLoaded = entry.kitchen.refreshedAt != nil
            AllUsedUpCard(
                title: hasLoaded ? "Nothing to buy" : "Open KeepFresh",
                message: hasLoaded ? "Your shopping list is empty" : "To bring your list over")
                .containerBackground(for: .widget) {
                    CardBackground(colors: [Color(watch: 0x243140), Color(watch: 0x151D26)])
                }
        } else {
            ToBuyCard(items: entry.kitchen.leftToBuy)
        }
    }
}

private struct ToBuyCard: View {
    let items: [ShoppingItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: "cart").widgetAccentable()
                Text("\(items.count) to buy")
                Spacer(minLength: 0)
                AvocadoMark().frame(width: 19, height: 19)
            }
            .font(.system(.headline, design: .rounded, weight: .bold))

            HStack(spacing: 8) {
                ForEach(items.prefix(3)) { item in
                    WidgetPicture(icon: item.product?.category.icon)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if items.count > 3 {
                    Text("+\(items.count - 3)").font(.system(.headline, design: .rounded, weight: .bold))
                }
            }
        }
        .foregroundStyle(.white)
        .cardMargins()
        .containerBackground(for: .widget) {
            CardBackground(colors: [Color(watch: 0x1F5A98), Color(watch: 0x123357)])
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(items.count) to buy, starting with \(items.first?.shortName ?? "")")
    }
}

private struct NextToBuyCard: View {
    let item: ShoppingItem
    let kitchen: Kitchen

    var body: some View {
        let color = item.storageLocation.watchColor
        let total = kitchen.shopping.count
        let inBasket = kitchen.basket.count

        HStack(spacing: 5) {
            WidgetPicture(icon: item.product?.category.icon)
                .frame(width: 52, height: 52)
                .padding(.leading, -7)
                .padding(.trailing, -5)

            VStack(alignment: .leading, spacing: 0) {
                Text(item.shortName)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text("\(item.storageLocation.watchTitle) \(inBasket)/\(total)")
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .layoutPriority(1)
                ViewThatFits {
                    BrandLine(isCompact: true)
                    AvocadoMark().frame(width: 14, height: 14)
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(intent: PutInBasketIntent(itemID: item.id)) {
                Image(systemName: "checkmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.watchScreen)
                    .frame(width: 37, height: 37)
                    .background(color, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Put \(item.watchName) in basket")
        }
        .cardMargins(vertical: 8)
        .containerBackground(for: .widget) {
            CardBackground(
                colors: [Color(watch: 0x2C4C6B), Color(watch: 0x15222E)],
                edge: (Double(inBasket) / Double(max(total, 1)), color))
        }
    }
}

struct BlueCircle: View {
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if renderingMode == .fullColor {
            LinearGradient(
                colors: [Color.watchBlue, Color(watch: 0x1A497C)],
                startPoint: .top,
                endPoint: .bottom)
                .clipShape(.circle)
        } else {
            AccessoryWidgetBackground()
        }
    }
}
