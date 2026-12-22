import Models
import SwiftUI
import WatchKitchen

/// Things bought before, one tap away, or anything else by voice, scribble or keyboard.
struct AddItemsView: View {
    @Environment(KitchenStore.self) private var store
    @State private var taps = 0

    private let columns = [GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5)]

    var body: some View {
        ScrollView {
            if store.kitchen.recent.isEmpty {
                Text("Things you buy will show up here, ready to add again.")
                    .watchFont(14)
                    .foregroundStyle(Color.watchSecondary)
                    .multilineTextAlignment(.center)
                    .padding()
            } else {
                LazyVGrid(columns: columns, spacing: 5) {
                    ForEach(store.kitchen.recent, id: \.id) { product in
                        tile(for: product)
                    }
                }
            }
        }
        .watchBottomBar {
            TextFieldLink(prompt: Text("Add to your list")) {
                Label("Something else", systemImage: "mic.fill")
            } onSubmit: { title in
                let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { return }
                store.add(title: title)
                taps += 1
            }
            .buttonStyle(.pill)
        }
        .sensoryFeedback(.selection, trigger: taps)
        .watchTitle("Add")
    }

    private func tile(for product: Product) -> some View {
        let added = store.kitchen.shoppingItem(for: product)
        let place = store.kitchen.usualPlace(for: product)

        return Button {
            taps += 1
            withAnimation(.snappy) {
                if let added {
                    store.removeFromList(added)
                } else {
                    store.add(product, to: place)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .top) {
                    GroceryPicture(product.category.icon)
                        .frame(width: 38.scaled, height: 38.scaled)
                    Spacer(minLength: 0)
                    Image(systemName: added == nil ? "plus" : "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(added == nil ? .white : Color.watchDoneText)
                        .frame(width: 22, height: 22)
                        .background(added == nil ? .white.opacity(0.16) : Color.watchGood, in: .circle)
                        .contentTransition(.symbolEffect(.replace))
                }
                Spacer(minLength: 0)
                Text(product.category.name)
                    .watchFont(13, .semibold)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.leading)
            }
            .padding(7)
            .frame(maxWidth: .infinity, minHeight: 80.scaled, alignment: .leading)
        }
        .buttonStyle(CardButtonStyle(color: added == nil ? place.watchColor.opacity(0.18) : .watchAdded))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(product.displayName)
        .accessibilityAddTraits(added == nil ? .isButton : [.isButton, .isSelected])
    }
}
