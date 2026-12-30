import Extensions
import Models
import SwiftUI
import WatchKitchen

/// The pantry, fridge and freezer, with a peek at what's in each.
struct KitchenView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator

    private let places: [StorageLocation] = [.pantry, .fridge, .freezer]

    var body: some View {
        Group {
            if store.kitchen.refreshedAt == nil, store.kitchen.inventory.isEmpty {
                NotLoadedScreen()
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(places, id: \.self) { place in
                            PlaceRow(place: place, items: store.kitchen.items(in: place))
                        }
                    }
                }
                .pullToSync()
            }
        }
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                CornerButton(title: "Menu", systemImage: "line.3.horizontal") { navigator.goBack() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                CornerButton(title: "Add", systemImage: "plus", tint: .watchBlue) { navigator.show(.recent(nil)) }
            }
        }
        .watchTitle("Kitchen")
    }
}

private struct PlaceRow: View {
    @Environment(Navigator.self) private var navigator
    let place: StorageLocation
    let items: [InventoryItem]

    var body: some View {
        Button { navigator.show(.place(place)) } label: {
            HStack(spacing: 8) {
                Image(systemName: place.icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(place.watchColor)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 0) {
                    Text(place.rawValue)
                        .watchFont(17, .semibold)
                    HStack(spacing: 4) {
                        if let soonest = items.first {
                            Circle()
                                .fill(soonest.consumptionUrgency.watchColor)
                                .frame(width: 6, height: 6)
                        }
                        Text(items.isEmpty ? "Empty" : "\(items.count) item\(items.count == 1 ? "" : "s")")
                            .watchFont(13)
                            .foregroundStyle(Color(watch: 0xC6D0DB))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    ForEach(items.prefix(2)) { item in
                        GroceryPicture(item.product.category.icon)
                    }
                }
                .frame(maxWidth: 74, maxHeight: 40, alignment: .trailing)
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .padding(.vertical, 5)
            .frame(minHeight: 54)
        }
        .buttonStyle(CardButtonStyle(color: place.watchColor.opacity(0.18)))
        .accessibilityElement(children: .combine)
    }
}

/// What's in one place, two to a shelf.
struct PlaceView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator
    let place: StorageLocation

    var body: some View {
        let items = store.kitchen.items(in: place)

        Group {
            if items.isEmpty {
                EmptyScreen(
                    title: "Nothing here",
                    titleColor: place.watchColor,
                    message: "Your \(place.rawValue.lowercased()) is empty")
            } else {
                ScrollView {
                    Shelves(
                        food: items,
                        product: \.product,
                        color: place.watchColor,
                        spokenDetail: { $0.expiryDate.time(.until).spoken },
                        choose: { navigator.show(.item($0.id, among: place)) })
                    { item in
                        Text(item.expiryDate.time(.until).plainLabel)
                            .foregroundStyle(item.consumptionUrgency.watchColor)
                    }
                }
                .pullToSync()
            }
        }
        .containerBackground(for: .navigation) {
            ZStack {
                Color.watchScreen
                RadialGradient(
                    colors: [place.watchColor.opacity(0.24), .clear],
                    center: .top,
                    startRadius: 0,
                    endRadius: 310.scaled)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                CornerButton(title: "Add", systemImage: "plus") { navigator.show(.recent(place)) }
            }
        }
        .watchTitle(place.rawValue, color: place.watchColor)
    }
}
