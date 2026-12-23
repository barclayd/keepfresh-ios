import Extensions
import Models
import SwiftUI
import WatchKitchen

/// Everything about to go into the kitchen and when it will go off, with one button to add the lot.
struct BasketView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator
    @State private var added: [ShoppingItem] = []
    @State private var isCancelling = false
    /// What was in the basket when the shop was cancelled, which stays up while this screen leaves.
    @State private var cancelled: [ShoppingItem]?

    var body: some View {
        let basket = cancelled ?? store.kitchen.basket

        Group {
            if !added.isEmpty {
                ShopAddedView(items: added)
            } else if basket.isEmpty {
                EmptyScreen(title: "Basket's empty", message: "Tick things off as you find them")
            } else {
                List {
                    ForEach(basket) { item in row(for: item) }
                }
                .watchBottomBar {
                    Button("Finish shop", systemImage: "checkmark") {
                        withAnimation(.snappy) {
                            added = basket
                            store.finishShop()
                        }
                    }
                    .buttonStyle(.pillDone)
                    .handGestureShortcut(.primaryAction)
                }
                .watchTitle("\(basket.count) to add", color: .watchDone)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        CornerButton(title: "Cancel shop", systemImage: "xmark", foreground: .watchCritical) {
                            isCancelling = true
                        }
                    }
                }
                .alert("Cancel shop?", isPresented: $isCancelling) {
                    Button("Cancel shop", role: .destructive) {
                        cancelled = basket
                        store.cancelShop()
                        navigator.leaveShop()
                    }
                    Button("Keep shopping", role: .cancel) {}
                } message: {
                    Text("Everything in your basket goes back on your list.")
                }
            }
        }
        .navigationBarBackButtonHidden(!added.isEmpty)
        .sensoryFeedback(.impact(weight: .light), trigger: cancelled != nil)
    }

    private func row(for item: ShoppingItem) -> some View {
        Button { navigator.show(.basketDate(item.id)) } label: {
            WatchRow(icon: item.product?.category.icon, name: item.watchName) {
                if let place = item.storageLocation {
                    PlaceLabel(place: place)
                }
            } accessory: {
                if item.storageLocation != nil {
                    DatePill(date: store.kitchen.expiryDate(for: item))
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(item.storageLocation == nil)
        .watchRowBackground()
        .swipeActions(edge: .trailing) {
            Button("Put back", systemImage: "arrow.uturn.backward") { store.setInBasket(false, item) }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DatePill: View {
    let date: Date

    var body: some View {
        let color = ConsumptionUrgency(expiringOn: date).watchColor

        VStack(spacing: -2) {
            Text(date, format: .dateTime.day())
                .font(.system(size: 16, weight: .bold, design: .rounded))
            Text(date, format: .dateTime.month(.abbreviated))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(color)
        .frame(width: 36, height: 34)
        .background(color.opacity(0.18), in: .rect(cornerRadius: 11, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Goes off \(date.formatted(date: .abbreviated, time: .omitted))")
    }
}

/// Changes when something in the basket goes off, or puts it back on the list.
struct BasketDateView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator
    let id: ShoppingItem.ID

    var body: some View {
        if let item = store.kitchen.shoppingItem(id: id), item.isInBasket {
            Editor(item: item, date: store.kitchen.expiryDate(for: item))
        } else {
            Color.clear.onAppear { navigator.leave(.basketDate(id)) }
        }
    }

    private struct Editor: View {
        @Environment(KitchenStore.self) private var store
        @Environment(Navigator.self) private var navigator
        @State private var days: Double

        let item: ShoppingItem

        init(item: ShoppingItem, date: Date) {
            self.item = item
            _days = State(initialValue: Double(max(date.time(.until).totalDays, 0)))
        }

        private var date: Date {
            Calendar.current.date(byAdding: .day, value: Int(days), to: Date()) ?? Date()
        }

        var body: some View {
            let color = ConsumptionUrgency(expiringOn: date).watchColor

            AdjusterCanvas(
                value: $days,
                range: 0...730,
                step: 1,
                spokenLabel: "Use by",
                spokenValue: date.formatted(date: .complete, time: .omitted))
            {
                Text(item.watchName)
                    .foregroundStyle(.white)
            } number: {
                VStack(spacing: -6.scaled) {
                    Text(date, format: .dateTime.day())
                        .font(.shrikhand(54.scaled))
                        .contentTransition(.numericText(value: days))
                    Text(date, format: .dateTime.month(.abbreviated))
                        .font(.system(size: 15.scaled, weight: .bold, design: .rounded))
                }
                .foregroundStyle(color)
            } caption: {
                Text(days == 0 ? "Use today" : "\(date.time(.until).plainLabel) left")
            } buttons: {
                Button("Put back") {
                    store.setInBasket(false, item)
                    navigator.goBack()
                }
                .buttonStyle(.pill)
                Button("Save") {
                    store.setExpiryDate(date, for: item)
                    navigator.goBack()
                }
                .buttonStyle(.pillOpen)
            }
            .overlay { EdgeRing(progress: 1, color: color.opacity(0.6)) }
        }
    }
}

/// How many things went where.
private struct ShopAddedView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(Navigator.self) private var navigator
    @State private var hasAppeared = false

    let items: [ShoppingItem]

    private var places: [(place: StorageLocation, count: Int)] {
        [StorageLocation.pantry, .fridge, .freezer].compactMap { place in
            let count = items.count { $0.storageLocation == place }
            return count > 0 ? (place, count) : nil
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "checkmark")
                .font(.system(size: 30.scaled, weight: .bold))
                .foregroundStyle(Color.watchDoneText)
                .frame(width: 64.scaled, height: 64.scaled)
                .background(Color.watchGood, in: .circle)
                .scaleEffect(hasAppeared ? 1 : 0.4)
                .accessibilityHidden(true)
            Text("\(items.count) added")
                .font(.shrikhand(28.scaled))
                .foregroundStyle(Color.watchGood)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            HStack(spacing: 5) {
                ForEach(places, id: \.place) { place, count in
                    Label("\(count)", systemImage: place.icon)
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 14.scaled, weight: .semibold, design: .rounded))
                        .foregroundStyle(place.watchColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(place.watchColor.opacity(0.18), in: .capsule)
                        .accessibilityLabel("\(count) in the \(place.rawValue.lowercased())")
                }
            }
            if store.status == .offline || store.status == .needsPhone {
                Text("Saved. It'll sync when you're back online")
                    .watchFont(12)
                    .foregroundStyle(Color.watchSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .onTapGesture { leave() }
        .accessibilityAction { leave() }
        .overlay { EdgeRing(progress: hasAppeared ? 1 : 0, color: .watchGood) }
        .sensoryFeedback(.success, trigger: hasAppeared)
        .task {
            withAnimation(.spring(duration: 0.6, bounce: 0.35)) { hasAppeared = true }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { leave() }
        }
    }

    private func leave() {
        navigator.path = [.today]
    }
}
