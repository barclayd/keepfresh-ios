import SwiftUI
import WatchKitchen

/// Everything in the watch app, starting from a kitchen.
public struct KeepFreshWatchView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var navigator = Navigator()

    @Bindable private var store: KitchenStore
    private let notifications: NotificationInbox

    public init(store: KitchenStore, notifications: NotificationInbox) {
        self.store = store
        self.notifications = notifications
    }

    public var body: some View {
        NavigationStack(path: $navigator.path) {
            MenuView()
                .navigationDestination(for: Route.self) { route in
                    destination(for: route)
                }
        }
        .sheet(item: $navigator.sheet) { sheet in
            NavigationStack {
                switch sheet {
                case let .open(item): OpenItemView(item: item)
                case let .finish(item): FinishItemView(item: item)
                case let .move(item, place): MoveItemView(item: item, place: place)
                }
            }
            .presentationBackground(.black)
        }
        .alert("That didn't save", isPresented: $store.wasChangeRefused) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("KeepFresh has put it back as it was. Try again in a moment.")
        }
        .environment(store)
        .environment(navigator)
        .preferredColorScheme(.dark)
        .onOpenURL { navigator.open($0) }
        .onChange(of: notifications.tapped, initial: true) { _, tap in
            guard let tap else { return }
            notifications.tapped = nil
            Task { await open(tap) }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active else { return }
            store.collectTicks()
            Task { await store.refresh() }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while await (try? Task.sleep(for: .seconds(20))) != nil {
                // Lowering your wrist cancels this, and a cancelled fetch would look like one that failed.
                await Task { await store.catchUp() }.value
            }
        }
    }

    /// The food can be newer than the watch's last refresh, or already gone.
    private func open(_ tap: NotificationInbox.Tap) async {
        if store.kitchen.item(tap.inventoryItemId) == nil { await store.refresh() }
        if let item = store.kitchen.item(tap.inventoryItemId) {
            navigator.open(item, action: tap.action)
        } else {
            navigator.open(KitchenLink.today.url)
        }
    }

    @ViewBuilder
    private func destination(for route: Route) -> some View {
        switch route {
        case .today: TodayView()
        case .kitchen: KitchenView()
        case let .place(place): PlaceView(place: place)
        case let .item(id, place): ItemPagerView(startingAt: id, among: place)
        case let .itemDetails(id): ItemDetailsView(id: id)
        case let .recent(place): RecentItemsView(place: place)
        case let .addToKitchen(product, place): AddToKitchenView(product: product, place: place)
        case .shoppingList: ShoppingListView()
        case .add: AddItemsView()
        case .shop: ShopView()
        case let .shoppingName(id): ShoppingNameView(id: id)
        case .basket: BasketView()
        case let .basketDate(id): BasketDateView(id: id)
        }
    }
}
