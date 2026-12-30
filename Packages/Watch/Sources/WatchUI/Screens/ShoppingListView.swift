import Models
import SwiftUI
import WatchKitchen

/// What's left to buy, then a way to finish once something's in the basket.
struct ShoppingListView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator

    var body: some View {
        content
            .navigationBarBackButtonHidden()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    CornerButton(title: "Menu", systemImage: "line.3.horizontal") {
                        navigator.path = []
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    CornerButton(title: "Add", systemImage: "plus") { navigator.show(.add) }
                }
            }
            .watchTitle("To buy")
    }

    @ViewBuilder
    private var content: some View {
        let kitchen = store.kitchen

        if kitchen.refreshedAt == nil, kitchen.shopping.isEmpty {
            NotLoadedScreen()
        } else if kitchen.shopping.isEmpty {
            EmptyScreen(title: "Your list is clear", message: "") {
                Button("Add items", systemImage: "plus") { navigator.show(.add) }
                    .buttonStyle(.pillBlue)
            }
        } else {
            list
                .pullToSync()
                .watchBottomBar {
                    if !kitchen.leftToBuy.isEmpty {
                        Button { navigator.show(.shop) } label: {
                            Label("Shop \(kitchen.basket.count)/\(kitchen.shopping.count)", systemImage: "cart")
                        }
                        .buttonStyle(.pillBlue)
                        .accessibilityLabel("Shop, \(kitchen.basket.count) of \(kitchen.shopping.count) in basket")
                    }
                }
        }
    }

    @ViewBuilder
    private var list: some View {
        let kitchen = store.kitchen

        if #available(watchOS 27, *) {
            List {
                ForEach(kitchen.leftToBuy) { item in row(for: item) }
                    .reorderable()
                    // Set inside the row, `reorderable` drops it.
                    .watchRowBackground()
                finishRow
                StaleNote()
            }
            .reorderContainer(for: ShoppingItem.self, itemID: \.id) { difference in
                let moved = difference.sources
                switch difference.destination.position {
                case let .before(id): store.moveInList { $0.move(moved, before: id) }
                case .end: store.moveInList { $0.move(moved, before: nil) }
                }
            }
        } else {
            List {
                ForEach(kitchen.leftToBuy) { item in row(for: item) }
                    .onMove { offsets, destination in
                        let left = store.kitchen.leftToBuy
                        let next = destination < left.count ? left[destination].id : nil
                        store.moveInList { $0.move(offsets.map { left[$0].id }, before: next) }
                    }
                    .watchRowBackground()
                finishRow
                StaleNote()
            }
        }
    }

    private func row(for item: ShoppingItem) -> some View {
        Button { store.setInBasket(true, item) } label: {
            WatchRow(icon: item.product?.category.icon, name: item.watchName) {
                if let place = item.storageLocation {
                    PlaceLabel(place: place)
                }
            } accessory: {
                Circle()
                    .strokeBorder(item.storageLocation.watchColor, lineWidth: 2.5)
                    .frame(width: 24, height: 24)
                    .padding(.horizontal, 4)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button("Remove", systemImage: "trash", role: .destructive) { store.removeFromList(item) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.watchName)
        .accessibilityValue(item.storageLocation.watchTitle)
        .accessibilityHint("Puts it in your basket")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var finishRow: some View {
        let count = store.kitchen.basket.count
        if count > 0 {
            Button { navigator.show(.basket) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "basket.fill")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color.watchGood)
                        .frame(width: 32)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Finish shop").watchFont(15, .semibold)
                        Text("\(count) in basket")
                            .watchFont(13)
                            .foregroundStyle(Color.watchDone)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
                .frame(minHeight: 46)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .watchRowBackground(.watchAdded)
        }
    }
}

extension [ShoppingItem] {
    /// Moves things to just before another, or to the end.
    mutating func move(_ ids: [ShoppingItem.ID], before target: ShoppingItem.ID?) {
        let moved = ids.compactMap { id in first { $0.id == id } }
        removeAll { ids.contains($0.id) }
        let index = target.flatMap { id in firstIndex { $0.id == id } } ?? endIndex
        insert(contentsOf: moved, at: index)
    }
}
