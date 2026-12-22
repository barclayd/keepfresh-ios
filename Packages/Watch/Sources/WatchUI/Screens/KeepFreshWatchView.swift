import SwiftUI
import WatchKitchen

/// Everything in the watch app, starting from a kitchen.
public struct KeepFreshWatchView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var navigator = Navigator()

    @Bindable private var store: KitchenStore

    public init(store: KitchenStore) {
        self.store = store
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
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active else { return }
            store.collectTicks()
            Task { await store.refresh() }
        }
    }

    @ViewBuilder
    private func destination(for route: Route) -> some View {
        switch route {
        case .today: TodayView()
        case .kitchen: KitchenView()
        case let .place(place): PlaceView(place: place)
        case let .item(id, place): ItemPagerView(startingAt: id, among: place)
        case let .itemName(id): ItemNameView(id: id)
        case .shoppingList: ShoppingListView()
        case .add: AddItemsView()
        case .shop: ShopView()
        case let .shoppingName(id): ShoppingNameView(id: id)
        case .basket: BasketView()
        case let .basketDate(id): BasketDateView(id: id)
        }
    }
}
