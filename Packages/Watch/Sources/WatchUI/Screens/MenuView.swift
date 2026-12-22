import Extensions
import SwiftUI
import WatchKitchen

struct MenuView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let kitchen = store.kitchen

        ScrollView {
            VStack(spacing: 3) {
                row("Today", icon: "leaf", tint: .watchGood, detail: soonest, background: .watchAdded, to: .today)
                row(
                    "Kitchen",
                    icon: "refrigerator",
                    tint: .watchFridge,
                    detail: count(kitchen.inventory.count, "item"),
                    to: .kitchen)
                row(
                    "Shopping list",
                    icon: "list.bullet",
                    tint: .watchPantry,
                    detail: kitchen.shopping.isEmpty ? "Nothing to buy" : "\(kitchen.leftToBuy.count) left to buy",
                    to: .shoppingList)
                row(
                    "Shop",
                    icon: "cart",
                    tint: .watchFridge,
                    detail: "\(kitchen.basket.count) of \(kitchen.shopping.count) in basket",
                    to: .shop)
            }
        }
        .watchTitle("KeepFresh", color: .watchGreen)
    }

    private var soonest: String {
        let inventory = store.kitchen.inventory
        guard let first = inventory.first else { return "Nothing to use up" }
        let days = first.expiryDate.time(.until).totalDays
        let together = inventory.count { $0.expiryDate.time(.until).totalDays == days }
        return switch days {
        case ..<0: "\(inventory.count { $0.expiryDate.time(.until).totalDays < 0 }) expired"
        case 0: "\(together) to use today"
        case 1: "\(together) to use tomorrow"
        default: "Next in \(first.expiryDate.time(.until).plainLabel)"
        }
    }

    private func count(_ number: Int, _ noun: String) -> String {
        "\(number) \(number == 1 ? noun : noun + "s")"
    }

    private func row(
        _ title: String,
        icon: String,
        tint: Color,
        detail: String,
        background: Color = .watchRow,
        to route: Route) -> some View
    {
        Button { navigator.show(route) } label: {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).watchFont(15, .semibold)
                    Text(detail)
                        .watchFont(13)
                        .foregroundStyle(Color.watchSecondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .frame(minHeight: 44)
        }
        .buttonStyle(CardButtonStyle(color: background))
        .accessibilityElement(children: .combine)
    }
}
