import Models
import SwiftUI
import WatchKitchen

/// One thing to find at a time, in the order the kitchen's places are laid out. The edge fills as the basket does.
struct ShopView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @State private var currentID: ShoppingItem.ID?
    @State private var ticks = 0

    var body: some View {
        let kitchen = store.kitchen
        let chosen = currentID.flatMap(kitchen.shoppingItem(id:))
        let current = chosen?.isInBasket == false ? chosen : kitchen.nextToBuy()

        Group {
            if let current {
                item(current, next: kitchen.nextToBuy(after: current.id))
                    .id(current.id)
                    .transition(.push(from: .trailing))
            } else if kitchen.refreshedAt == nil, kitchen.shopping.isEmpty {
                NotLoadedScreen()
            } else if kitchen.shopping.isEmpty {
                EmptyScreen(title: "Your list is clear", message: "") {
                    Button("Add items", systemImage: "plus") { navigator.replaceTop(with: .add) }
                        .buttonStyle(.pillBlue)
                }
            } else {
                Color.clear
            }
        }
        .overlay {
            if current != nil {
                EdgeRing(progress: progress, color: current?.storageLocation.watchColor ?? .watchGood)
            }
        }
        .containerBackground(for: .navigation) {
            if let current, !isLuminanceReduced {
                ZStack {
                    Color.watchScreen
                    RadialGradient(
                        colors: [current.storageLocation.watchColor.opacity(0.27), .clear],
                        center: .topLeading,
                        startRadius: 0,
                        endRadius: 280.scaled)
                }
            }
        }
        .navigationBarBackButtonHidden(isLuminanceReduced)
        .toolbar {
            if !kitchen.basket.isEmpty, current != nil, !isLuminanceReduced {
                ToolbarItem(placement: .topBarTrailing) {
                    CornerButton(title: "Finish shop", systemImage: "basket") { navigator.show(.basket) }
                }
            }
        }
        .watchTitle(
            current?.storageLocation.watchTitle ?? "",
            color: current?.storageLocation.watchColor ?? .white)
        .sensoryFeedback(.impact(weight: .light), trigger: ticks)
        .onChange(of: current?.id, initial: true) { _, id in
            if id == nil, !kitchen.basket.isEmpty { navigator.replaceTop(with: .basket) }
        }
    }

    private var progress: Double {
        let kitchen = store.kitchen
        return kitchen.shopping.isEmpty ? 0 : Double(kitchen.basket.count) / Double(kitchen.shopping.count)
    }

    private func item(_ item: ShoppingItem, next: ShoppingItem?) -> some View {
        let kitchen = store.kitchen
        let place = item.storageLocation
        let shared = kitchen.shoppingRoute.filter { $0.storageLocation == place }
        let found = shared.count { $0.isInBasket }

        return HeroCanvas(
            name: item.watchName,
            detail: HeroDetail(
                text: item.watchDetail,
                trailing: "\(found)/\(shared.count)",
                trailingColor: place.watchColor),
            showFullName: { navigator.show(.shoppingName(item.id)) })
        {
            GroceryPicture(item.product?.category.icon)
        } side: {
            if let next {
                Button { skip(to: next) } label: {
                    VStack(spacing: 2) {
                        Text("Next")
                            .font(.system(size: max(13.scaled, 11), design: .rounded))
                            .foregroundStyle(Color.watchSecondary)
                        GroceryPicture(next.product?.category.icon)
                            .frame(width: 38.scaled, height: 38.scaled)
                            .opacity(0.75)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .opacity(isLuminanceReduced ? 0 : 1)
                .accessibilityLabel("Skip to \(next.watchName)")
            } else {
                Color.clear
            }
        } buttons: {
            Button { navigator.show(.shoppingList) } label: {
                Image(systemName: "list.bullet").frame(width: 35)
            }
            .buttonStyle(PillButtonStyle(fillsWidth: false))
            .accessibilityLabel("Shopping list")

            Button { putInBasket(item, next: next) } label: {
                Image(systemName: "checkmark")
            }
            .buttonStyle(PillButtonStyle(background: place.watchColor, foreground: .watchOpenText))
            .handGestureShortcut(.primaryAction)
            .accessibilityLabel("Put \(item.watchName) in basket")
        }
    }

    private func skip(to next: ShoppingItem) {
        withAnimation(.snappy) { currentID = next.id }
    }

    private func putInBasket(_ item: ShoppingItem, next: ShoppingItem?) {
        ticks += 1
        withAnimation(.snappy) {
            store.setInBasket(true, item)
            currentID = next?.id
        }
    }
}
