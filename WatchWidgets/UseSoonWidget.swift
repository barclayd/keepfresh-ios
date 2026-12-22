import Extensions
import Models
import SwiftUI
import WatchKitchen
import WatchUI
import WidgetKit

/// The next thing to eat.
struct UseSoonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: WidgetKind.useSoon,
            provider: KitchenTimeline { $0.useSoonDates })
        { entry in
            UseSoonView(entry: entry)
        }
        .configurationDisplayName("Use soon")
        .description("The next thing to eat, and how long it has left.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryCorner, .accessoryInline])
        .contentMarginsDisabled()
    }
}

private struct UseSoonView: View {
    @Environment(\.widgetFamily) private var family

    let entry: KitchenEntry

    var body: some View {
        if let item = entry.kitchen.inventory.first {
            let left = item.expiryDate.time(.until, from: entry.date)
            let color = item.consumptionUrgency(on: entry.date).watchColor
            let timeLeft = item.timeLeft(on: entry.date)

            Group {
                switch family {
                case .accessoryCircular:
                    TimeLeftRing(icon: item.product.category.icon, label: left.shortLabel, timeLeft: timeLeft, color: color)
                        .containerBackground(.clear, for: .widget)
                case .accessoryCorner:
                    WidgetPicture(icon: item.product.category.icon)
                        .widgetLabel {
                            Text(left.spoken).foregroundStyle(color)
                        }
                        .containerBackground(.clear, for: .widget)
                case .accessoryInline:
                    Label("\(item.product.category.name), \(left.plainLabel.lowercased())", systemImage: "leaf")
                        .containerBackground(.clear, for: .widget)
                default:
                    UseSoonCard(item: item, left: left, color: color)
                        .cardMargins(vertical: 8)
                        .containerBackground(for: .widget) {
                            CardBackground(
                                colors: item.consumptionUrgency(on: entry.date).cardColors,
                                edge: (timeLeft, color))
                        }
                }
            }
            .widgetURL(KitchenLink.item(item.id).url)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(item.product.displayName), \(left.spoken)")
        } else {
            NothingLeftView(kitchen: entry.kitchen, family: family)
                .widgetURL(KitchenLink.today.url)
        }
    }
}

/// An open ring that empties as the days go. The system gauge only moves a dot along a full ring.
private struct TimeLeftRing: View {
    let icon: String?
    let label: String
    let timeLeft: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)

            ZStack {
                ring(to: 1, size: size).opacity(0.25)
                ring(to: timeLeft, size: size).widgetAccentable()
                WidgetPicture(icon: icon)
                    .frame(width: size * 0.6, height: size * 0.6)
                    .offset(y: size * -0.09)
                Text(label)
                    .font(.system(size: size * 0.3, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: size * 0.5)
                    .offset(y: size * 0.37)
                    .widgetAccentable()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func ring(to amount: Double, size: CGFloat) -> some View {
        Circle()
            .trim(from: 0, to: 0.75 * min(max(amount, 0), 1))
            .stroke(color, style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
            .rotationEffect(.degrees(135))
            .padding(size * 0.045)
    }
}

private struct UseSoonCard: View {
    let item: InventoryItem
    let left: RelativeTime
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            WidgetPicture(icon: item.product.category.icon)
                .frame(maxWidth: 65, maxHeight: 65)

            VStack(alignment: .leading, spacing: 0) {
                Text(item.product.category.name)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if left.amount == 0 {
                        Text("Today").font(.shrikhand(21))
                    } else {
                        Text(abs(left.amount), format: .number).font(.shrikhand(24))
                        Text(left.caption).font(.system(.subheadline, design: .rounded, weight: .semibold))
                    }
                }
                .foregroundStyle(color)
                .widgetAccentable()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)

                ViewThatFits(in: .vertical) {
                    BrandLine()
                    EmptyView()
                }
            }
            Spacer(minLength: 0)
        }
    }
}

struct NothingLeftView: View {
    let kitchen: Kitchen
    let family: WidgetFamily

    private var hasLoaded: Bool {
        kitchen.refreshedAt != nil
    }

    private var title: LocalizedStringKey {
        hasLoaded ? "All used up" : "Open KeepFresh"
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            AvocadoMark().padding(6).containerBackground(.clear, for: .widget)
        case .accessoryCorner:
            AvocadoMark()
                .widgetLabel(title)
                .containerBackground(.clear, for: .widget)
        case .accessoryInline:
            Label(title, systemImage: "leaf").containerBackground(.clear, for: .widget)
        default:
            AllUsedUpCard(title: title, message: hasLoaded ? "Nothing left to eat" : "To bring your kitchen over")
                .containerBackground(for: .widget) {
                    CardBackground(colors: [Color(watch: 0x243140), Color(watch: 0x151D26)])
                }
        }
    }
}

extension ConsumptionUrgency {
    var cardColors: [Color] {
        switch self {
        case .critical: [Color(watch: 0x5A2A22), Color(watch: 0x241412)]
        case .attention: [Color(watch: 0x54431F), Color(watch: 0x221C10)]
        case .good: [Color(watch: 0x25472E), Color(watch: 0x122117)]
        }
    }
}
