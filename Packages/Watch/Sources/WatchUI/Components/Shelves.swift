import Models
import SwiftUI

/// Food standing two to a shelf. The picture is the main thing, with a name and a short line underneath.
struct Shelves<Food: Identifiable, Detail: View>: View {
    let food: [Food]
    let product: (Food) -> Product
    let color: Color
    var nameLines = 2
    /// What VoiceOver says after the name.
    let spokenDetail: (Food) -> String
    let choose: (Food) -> Void
    @ViewBuilder var detail: (Food) -> Detail

    var body: some View {
        LazyVStack(spacing: 12) {
            ForEach(Array(stride(from: 0, to: food.count, by: 2)), id: \.self) { start in
                shelf(Array(food[start ..< min(start + 2, food.count)]))
            }
        }
        .padding(.horizontal, 4)
    }

    private func shelf(_ food: [Food]) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 4) {
                ForEach(food) { item in
                    Button { choose(item) } label: {
                        GroceryPicture(product(item).category.icon)
                            .frame(maxWidth: .infinity)
                            .frame(height: 76.scaled)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    // The name below does the same thing, so VoiceOver only needs that one.
                    .accessibilityLabel(product(item).displayName)
                    .accessibilityHidden(true)
                }
                if food.count == 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
            }
            ShelfEdge(color: color)
                .padding(.bottom, 2)
            HStack(alignment: .top, spacing: 8) {
                ForEach(food) { item in
                    Button { choose(item) } label: {
                        VStack(spacing: 0) {
                            Text(product(item).displayName)
                                .watchFont(14, .semibold)
                                .lineLimit(nameLines)
                                .minimumScaleFactor(0.8)
                            detail(item)
                                .watchFont(14, .semibold)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(product(item).displayName)
                    .accessibilityValue(spokenDetail(item))
                }
                if food.count == 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
            }
        }
    }
}

struct ShelfEdge: View {
    let color: Color

    var body: some View {
        Capsule()
            .fill(LinearGradient(
                colors: [color.opacity(0.8), color.opacity(0.33)],
                startPoint: .top,
                endPoint: .bottom))
            .frame(height: 5)
    }
}
