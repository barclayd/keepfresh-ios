import Extensions
import Models
import SwiftUI
import WatchKitchen

/// Where something is going and when to use it by, both already filled in, then one tap to add it.
struct AddToKitchenView: View {
    @Environment(KitchenStore.self) private var store
    let product: Product
    let place: StorageLocation?

    var body: some View {
        let startingPlace = place ?? store.kitchen.usualPlace(for: product) ?? .pantry

        Editor(
            product: product,
            openedFrom: place,
            place: startingPlace,
            days: store.kitchen.daysItKeeps(product, in: startingPlace))
    }

    private struct Editor: View {
        @Environment(KitchenStore.self) private var store
        @Environment(Navigator.self) private var navigator
        @State private var place: StorageLocation
        @State private var days: Double
        /// The days we last filled in ourselves. Once they've been changed, only a new place changes them again.
        @State private var suggestion: Double
        @State private var isAdded = false

        let product: Product
        let openedFrom: StorageLocation?

        /// The days are there from the first frame, so the ring doesn't change colour as the screen arrives.
        init(product: Product, openedFrom: StorageLocation?, place: StorageLocation, days: Double) {
            self.product = product
            self.openedFrom = openedFrom
            _place = State(initialValue: place)
            _days = State(initialValue: days)
            _suggestion = State(initialValue: days)
        }

        private var date: Date {
            Calendar.current.date(byAdding: .day, value: Int(days), to: Date()) ?? Date()
        }

        private var suggestedDate: Date? {
            store.kitchen.expiryDate(adding: product, to: place)
        }

        private var isSuggested: Bool { suggestedDate != nil && days == suggestion }

        var body: some View {
            ZStack {
                if isAdded {
                    AddedToKitchenView(product: product, place: place) {
                        navigator.leave(.addToKitchen(product, in: openedFrom))
                    }
                    .transition(.opacity)
                } else {
                    canvas.transition(.opacity)
                }
            }
            // How long it keeps can arrive after the screen does.
            .onChange(of: suggestedDate?.formatted(date: .numeric, time: .omitted)) {
                if days == suggestion { withAnimation(.snappy) { fillIn() } }
            }
            .sensoryFeedback(.selection, trigger: place)
            .sensoryFeedback(.success, trigger: isAdded)
        }

        private var canvas: some View {
            let color = ConsumptionUrgency(expiringOn: date).watchColor

            return AdjusterCanvas(
                value: $days,
                range: 0...730,
                step: 1,
                spokenLabel: "Use by",
                spokenValue: date.formatted(date: .complete, time: .omitted))
            {
                Text(
                    "\(Text("Add").foregroundStyle(Color.watchSecondary)) \(Text(product.displayName).foregroundStyle(place.watchColor))")
            } number: {
                VStack(spacing: -6.scaled) {
                    Text(date, format: .dateTime.day())
                        .font(.shrikhand(54.scaled))
                        .contentTransition(.numericText(value: days))
                    Text(date, format: .dateTime.month(.abbreviated))
                        .font(.system(size: 15.scaled, weight: .bold, design: .rounded))
                        .contentTransition(.numericText(value: days))
                }
                .foregroundStyle(color)
            } caption: {
                HStack(spacing: 4) {
                    if isSuggested {
                        Image(systemName: "sparkle")
                            .foregroundStyle(Color.watchSparkle)
                            .accessibilityHidden(true)
                    }
                    Text(days == 0 ? "Use today" : "\(date.time(.until).plainLabel) left")
                }
            } buttons: {
                Button { move(to: place.next) } label: { PlaceButtonLabel(place: place, meaning: .keptHere) }
                    .buttonStyle(.pill)
                    .accessibilityLabel("Kept in the \(place.rawValue.lowercased())")
                    .accessibilityHint("Changes to the \(place.next.rawValue.lowercased())")
                Button("Add") {
                    store.addToKitchen(product, in: place, expiryDate: date)
                    withAnimation(.snappy) { isAdded = true }
                }
                .buttonStyle(.pillOpen)
                .handGestureShortcut(.primaryAction)
            }
            .overlay { EdgeRing(progress: 1, color: color.opacity(0.6)) }
        }

        private func move(to place: StorageLocation) {
            withAnimation(.snappy) {
                self.place = place
                fillIn()
            }
        }

        private func fillIn() {
            suggestion = store.kitchen.daysItKeeps(product, in: place)
            days = suggestion
        }
    }
}

private extension Kitchen {
    func daysItKeeps(_ product: Product, in place: StorageLocation) -> Double {
        Double(max(expiryDate(adding: product, to: place)?.time(.until).totalDays ?? 0, 0))
    }
}

private extension StorageLocation {
    var next: StorageLocation {
        switch self {
        case .pantry: .fridge
        case .fridge: .freezer
        case .freezer: .pantry
        }
    }
}

/// It lands on its shelf, then the screen goes back for the next thing.
private struct AddedToKitchenView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var hasLanded = false

    let product: Product
    let place: StorageLocation
    let leave: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            GroceryPicture(product.category.icon)
                .frame(width: 84.scaled, height: 84.scaled)
                .offset(y: hasLanded || reducesMotion ? 0 : -70.scaled)
                .opacity(hasLanded ? 1 : 0)
            ShelfEdge(color: place.watchColor)
                .frame(width: 112.scaled)
            Text("In the \(place.rawValue.lowercased())")
                .font(.shrikhand(22.scaled))
                .foregroundStyle(place.watchColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(product.displayName) is in the \(place.rawValue.lowercased())")
        .accessibilityAction { leave() }
        .overlay { EdgeRing(progress: hasLanded ? 1 : 0, color: place.watchColor) }
        .task {
            withAnimation(.spring(duration: 0.55, bounce: 0.4)) { hasLanded = true }
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled { leave() }
        }
    }
}
