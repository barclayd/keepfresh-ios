import Models
import SwiftUI
import WatchKitchen

/// One thing to find at a time, in the order the kitchen's places are laid out. The edge fills as the basket does.
///
/// It's one screen from start to finish: the ring, title and buttons stay where they are as things are found, and only
/// the pictures and words change.
struct ShopView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Namespace private var pictures
    @State private var currentID: ShoppingItem.ID?
    @State private var ticks = 0

    var body: some View {
        let kitchen = store.kitchen
        let chosen = currentID.flatMap(kitchen.shoppingItem(id:))
        let toFind = chosen?.isInBasket == false ? chosen : kitchen.nextToBuy()
        // The last thing found stays up while the ring closes.
        let current = toFind ?? chosen
        let isDone = toFind == nil && !kitchen.basket.isEmpty

        // Not a `Group`, which would give each item a ring and background of its own.
        ZStack {
            if let current {
                item(current, next: kitchen.nextToBuy(after: current.id))
                    .allowsHitTesting(!isDone)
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
                .animation(.smooth(duration: 0.5), value: current.storageLocation)
            }
        }
        .navigationBarBackButtonHidden(isLuminanceReduced)
        .toolbar {
            // There from the start, so that the first item found doesn't push the time and the title aside.
            if current != nil, !isLuminanceReduced {
                ToolbarItem(placement: .topBarTrailing) {
                    CornerButton(
                        title: "Finish shop",
                        systemImage: "basket",
                        foreground: kitchen.basket.isEmpty ? .watchSecondary.opacity(0.6) : .white)
                    { navigator.show(.basket) }
                        .disabled(kitchen.basket.isEmpty)
                }
            }
        }
        .watchTitle(
            current?.storageLocation.watchTitle ?? "",
            color: current?.storageLocation.watchColor ?? .white)
        .sensoryFeedback(.impact(weight: .light), trigger: ticks)
        .task(id: isDone) {
            guard isDone else { return }
            if current != nil { try? await Task.sleep(for: .seconds(0.8)) }
            if !Task.isCancelled { navigator.replaceTop(with: .basket) }
        }
    }

    private var progress: Double {
        let kitchen = store.kitchen
        return kitchen.shopping.isEmpty ? 0 : Double(kitchen.basket.count) / Double(kitchen.shopping.count)
    }

    private func item(_ item: ShoppingItem, next: ShoppingItem?) -> some View {
        let kitchen = store.kitchen
        let place = item.storageLocation

        return HeroCanvas(
            name: item.watchName,
            detail: HeroDetail(
                text: item.watchDetail,
                trailing: "\(kitchen.basket.count)/\(kitchen.shopping.count)",
                trailingColor: place.watchColor),
            showFullName: { navigator.show(.shoppingName(item.id)) })
        {
            picture(of: item)
        } side: {
            if let next {
                Button { skip(to: next) } label: {
                    VStack(spacing: 2) {
                        Text("Next")
                            .font(.system(size: max(13.scaled, 11), design: .rounded))
                            .foregroundStyle(Color.watchSecondary)
                        picture(of: next)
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
                .transition(.opacity)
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
                    .symbolEffect(.bounce, value: ticks)
            }
            .buttonStyle(PillButtonStyle(background: place.watchColor, foreground: .watchOpenText))
            .handGestureShortcut(.primaryAction)
            .accessibilityLabel("Put \(item.watchName) in basket")
        }
    }

    /// The next picture grows into place as the one before it leaves.
    private func picture(of item: ShoppingItem) -> some View {
        GroceryPicture(item.product?.category.icon)
            .matchedGeometryEffect(id: item.id, in: pictures)
            .id(item.id)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
    }

    private func skip(to next: ShoppingItem) {
        withAnimation(.snappy) { currentID = next.id }
    }

    private func putInBasket(_ item: ShoppingItem, next: ShoppingItem?) {
        ticks += 1
        withAnimation(.snappy) {
            store.setInBasket(true, item)
            currentID = next?.id ?? item.id
        }
    }
}
