import Extensions
import Models
import SwiftUI
import WatchKitchen

/// One item at a time. The crown moves to the next to go off.
struct ItemPagerView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator
    @State private var selection: InventoryItem.ID

    let id: InventoryItem.ID
    let place: StorageLocation?

    init(startingAt id: InventoryItem.ID, among place: StorageLocation?) {
        self.id = id
        _selection = State(initialValue: id)
        self.place = place
    }

    private var items: [InventoryItem] {
        place.map(store.kitchen.items(in:)) ?? store.kitchen.inventory
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(items) { item in
                ItemView(item: item).tag(item.id)
            }
        }
        .tabViewStyle(.verticalPage)
        .scrollIndicators(navigator.sheet == nil ? .automatic : .hidden)
        .sensoryFeedback(.selection, trigger: selection)
        .onChange(of: items.map(\.id), initial: true) { _, ids in
            if !ids.contains(selection) { navigator.leave(.item(id, among: place)) }
        }
    }
}

private struct ItemView: View {
    @Environment(Navigator.self) private var navigator
    let item: InventoryItem

    var body: some View {
        let time = item.expiryDate.time(.until)
        let color = item.consumptionUrgency.watchColor
        let hasExpired = time.totalDays < 0

        HeroCanvas(
            name: item.product.displayName,
            detail: HeroDetail(place: item.storageLocation, text: item.product.watchDetail),
            showFullName: { navigator.show(.itemName(item.id)) })
        {
            GroceryPicture(item.product.category.icon)
                .saturation(hasExpired ? 0.35 : 1)
        } side: {
            HeroNumber(value: abs(time.amount).formatted(), caption: time.caption, color: color)
        } buttons: {
            if item.canBeOpened {
                Button("Open") { navigator.sheet = .open(item) }
                    .buttonStyle(.pill)
            }
            Button("Done", systemImage: "checkmark") { navigator.sheet = .finish(item) }
                .buttonStyle(.pillDone)
                .handGestureShortcut(.primaryAction)
        }
        .overlay { EdgeRing(progress: item.timeLeft(), color: color) }
    }
}

/// A number big enough to read at arm's length, with a few words under it.
struct HeroNumber: View {
    let value: String
    let caption: String
    let color: Color

    var body: some View {
        GeometryReader { space in
            VStack(spacing: -4) {
                Text(value)
                    .font(.shrikhand(min(73.scaled, space.size.height * 0.84)))
                    .minimumScaleFactor(0.4)
                    .contentTransition(.numericText())
                Text(caption)
                    .font(.system(size: max(14.scaled, 12), weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.8)
            }
            .lineLimit(1)
            .foregroundStyle(color)
            .frame(width: space.size.width, height: space.size.height)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The whole name, however long, for when there wasn't room for it.
struct ItemNameView: View {
    @Environment(KitchenStore.self) private var store
    let id: InventoryItem.ID

    var body: some View {
        if let item = store.kitchen.inventory.first(where: { $0.id == id }) {
            FullNameView(product: item.product, name: item.product.name)
                .overlay { EdgeRing(progress: item.timeLeft(), color: item.consumptionUrgency.watchColor) }
        }
    }
}

struct ShoppingNameView: View {
    @Environment(KitchenStore.self) private var store
    let id: ShoppingItem.ID

    var body: some View {
        if let item = store.kitchen.shoppingItem(id: id) {
            FullNameView(product: item.product, name: item.product?.name ?? item.watchName)
        }
    }
}

private struct FullNameView: View {
    let product: Product?
    let name: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text(name)
                    .watchFont(17, .semibold)
                    .fixedSize(horizontal: false, vertical: true)
                if let product {
                    Text(product.watchDetail)
                        .watchFont(14)
                        .foregroundStyle(Color.watchSecondary)
                    Text(product.category.name)
                        .watchFont(14)
                        .foregroundStyle(Color.watchSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.bottom, 20)
        }
    }
}
