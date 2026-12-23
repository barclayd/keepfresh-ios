import Models
import SwiftUI
import WatchKitchen

/// Food the kitchen has had before, ready to put back in it. Found by its picture, or by name in a list.
struct RecentItemsView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator
    @AppStorage("showsRecentItemsAsList") private var isList = false
    /// Kept in the order they were first shown, so adding one doesn't shuffle the rest.
    @State private var products: [Product] = []

    let place: StorageLocation?

    private var color: Color { place?.watchColor ?? .watchGreen }

    var body: some View {
        Group {
            if products.isEmpty {
                EmptyScreen(
                    title: "Nothing yet",
                    titleColor: color,
                    message: "Food you add on your iPhone will show up here")
            } else if isList {
                List(products) { product in
                    Button { choose(product) } label: {
                        WatchRow(icon: product.category.icon, name: product.displayName) {
                            if let place = place ?? store.kitchen.usualPlace(for: product) {
                                PlaceLabel(place: place, text: product.watchDetail)
                            } else {
                                Text(product.watchDetail)
                            }
                        } accessory: {
                            EmptyView()
                        }
                    }
                    .watchRowBackground()
                }
                .transition(.opacity)
            } else {
                ScrollView {
                    Shelves(
                        food: products,
                        product: \.self,
                        color: color,
                        nameLines: 3,
                        spokenDetail: \.watchDetail,
                        choose: choose)
                    { _ in EmptyView() }
                }
                .transition(.opacity)
            }
        }
        .containerBackground(for: .navigation) {
            ZStack {
                Color.watchScreen
                RadialGradient(
                    colors: [color.opacity(0.24), .clear],
                    center: .top,
                    startRadius: 0,
                    endRadius: 310.scaled)
            }
        }
        .toolbar {
            if !products.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    CornerButton(
                        title: isList ? "Show pictures" : "Show as a list",
                        systemImage: isList ? "square.grid.2x2" : "list.bullet")
                    {
                        withAnimation(.snappy) { isList.toggle() }
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: isList)
        .onChange(of: store.kitchen.recent, initial: true) { _, recent in
            let new = recent.filter { product in !products.contains { $0.id == product.id } }
            products += new.filter(belongs) + new.filter { !belongs($0) }
        }
        .watchTitle("Recent", color: color)
    }

    /// What usually lives in the place this was opened from comes first.
    private func belongs(_ product: Product) -> Bool {
        place == nil || store.kitchen.usualPlace(for: product) == place
    }

    private func choose(_ product: Product) {
        navigator.show(.addToKitchen(product, in: place))
    }
}
