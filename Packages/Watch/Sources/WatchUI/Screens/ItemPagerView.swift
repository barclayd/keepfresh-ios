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
            guard !ids.contains(selection) else { return }
            // Something added on the watch gets its real number once the server has it.
            if let current = store.kitchen.item(selection)?.id, ids.contains(current) {
                selection = current
            } else {
                navigator.leave(.item(id, among: place))
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                CornerButton(title: "Details", systemImage: "ellipsis") { navigator.show(.itemDetails(selection)) }
            }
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
            // The size is the first thing to go when there isn't room for it all.
            detail: ViewThatFits(in: .horizontal) {
                ForEach([item.product.watchDetail, item.product.brand.name], id: \.self) { text in
                    HeroDetail(place: item.storageLocation, text: text, predictedUse: item.predictedUse)
                }
            },
            showFullName: { navigator.show(.itemDetails(item.id)) })
        {
            GroceryPicture(item.product.category.icon)
                .saturation(hasExpired ? 0.35 : 1)
        } side: {
            HeroNumber(value: abs(time.amount).formatted(), caption: time.caption, color: color)
        } buttons: {
            if item.canBeOpened {
                Button("Open") { navigator.sheet = .open(item) }
                    .buttonStyle(.pill)
            } else if let next = item.nextStorageLocation {
                Button { navigator.sheet = .move(item, to: next) } label: {
                    PlaceButtonLabel(place: next, meaning: .moveHere)
                }
                .buttonStyle(.pill)
                .accessibilityLabel("Move to \(next.rawValue.lowercased())")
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

/// The whole name, however long, with what there wasn't room for and the other places it could go.
struct ItemDetailsView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator
    let id: InventoryItem.ID

    var body: some View {
        if let item = store.kitchen.item(id) {
            FullNameView(product: item.product, name: item.product.name) {
                if let predictedUse = item.predictedUse {
                    HStack {
                        Text("Predicted use")
                        Spacer(minLength: 4)
                        PredictedUse(percentage: predictedUse)
                    }
                    .watchFont(14)
                    .padding(.top, 4)
                }
                VStack(spacing: 4) {
                    ForEach(StorageLocation.allCases.filter { $0 != item.storageLocation }) { place in
                        moveButton(for: item, to: place)
                    }
                }
                .padding(.horizontal, -6)
                .padding(.top, 6)
            }
            .overlay { EdgeRing(progress: item.timeLeft(), color: item.consumptionUrgency.watchColor) }
        } else {
            Color.clear.onAppear { navigator.leave(.itemDetails(id)) }
        }
    }

    private func moveButton(for item: InventoryItem, to place: StorageLocation) -> some View {
        let newDate = store.kitchen.expiryDate(moving: item, to: place)
        let isLongerLasting = store.kitchen.longerLastingPlace(for: item) == place

        return Button { navigator.sheet = .move(item, to: place) } label: {
            HStack(spacing: 8) {
                Image(systemName: place.icon)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(place.watchColor)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Move to \(place.rawValue.lowercased())")
                        .watchFont(15, .semibold)
                    if let newDate {
                        HStack(spacing: 3) {
                            if isLongerLasting {
                                Image(systemName: "sparkle")
                                    .foregroundStyle(Color.watchSparkle)
                                    .accessibilityHidden(true)
                            }
                            Text("Lasts until \(newDate.formatted(.dateTime.day().month(.abbreviated)))")
                                .foregroundStyle(isLongerLasting ? .white : Color.watchSecondary)
                        }
                        .watchFont(13)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(minHeight: 46)
        }
        .buttonStyle(CardButtonStyle(color: place.watchColor.opacity(0.18)))
    }
}

struct ShoppingNameView: View {
    @Environment(KitchenStore.self) private var store
    let id: ShoppingItem.ID

    var body: some View {
        if let item = store.kitchen.shoppingItem(id: id) {
            FullNameView(product: item.product, name: item.product?.name ?? item.watchName) { EmptyView() }
        }
    }
}

private struct FullNameView<More: View>: View {
    let product: Product?
    let name: String
    @ViewBuilder var more: More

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
                more
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.bottom, 20)
        }
    }
}
