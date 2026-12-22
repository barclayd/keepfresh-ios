import Models
import SwiftUI
import WatchKitchen

/// Asks how much is being thrown away. Nothing at all earns some confetti.
struct FinishItemView: View {
    @Environment(KitchenStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var waste = 25.0
    @State private var hasFinished = false

    let item: InventoryItem

    private var percentage: Int {
        Int((waste / 5).rounded() * 5)
    }

    var body: some View {
        if hasFinished, percentage == 0 {
            NoWasteView(product: item.product)
        } else {
            question
        }
    }

    private var question: some View {
        let color: Color = percentage == 0 ? .watchGood : .watchWaste

        return AdjusterCanvas(
            value: $waste,
            range: 0...100,
            step: 5,
            spokenLabel: "Waste",
            spokenValue: "\(percentage) percent")
        {
            Text("How much is left?").lineLimit(1)
        } number: {
            Text(percentage, format: .number)
                .font(.shrikhand(56.scaled))
                .foregroundStyle(color)
                .contentTransition(.numericText(value: Double(percentage)))
        } caption: {
            HStack(spacing: 4) {
                Image(systemName: "sparkle")
                    .foregroundStyle(Color.watchSparkle)
                    .accessibilityHidden(true)
                Text("% waste")
            }
        } buttons: {
            if percentage == 0 {
                Button("Finish", systemImage: "checkmark", action: finish)
                    .buttonStyle(.pillDone)
                    .handGestureShortcut(.primaryAction)
            } else {
                Button("Discard", systemImage: "trash", action: finish)
                    .buttonStyle(.pillDiscard)
            }
        }
        .overlay { EdgeRing(progress: max(waste / 100, 0.02), color: color) }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: hasFinished)
    }

    private func finish() {
        withAnimation(.snappy) { hasFinished = true }
        store.finish(item, wastePercentage: percentage)
        if percentage > 0 { dismiss() }
    }
}

/// A well-earned moment.
struct NoWasteView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @State private var hasLanded = false

    let product: Product

    var body: some View {
        ZStack {
            if !reduceMotion { ConfettiView() }
            VStack(spacing: 2) {
                GroceryPicture(product.category.icon)
                    .frame(width: 84.scaled, height: 84.scaled)
                    .scaleEffect(hasLanded ? 1 : 0.3)
                    .rotationEffect(.degrees(hasLanded ? 0 : -14))
                Text("No waste")
                    .font(.shrikhand(33.scaled))
                    .foregroundStyle(Color.watchGood)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("\(product.displayName) finished")
                    .watchFont(14)
                    .foregroundStyle(Color.watchSecondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 18.scaled)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .onTapGesture { dismiss() }
        .accessibilityElement(children: .combine)
        .accessibilityAction { dismiss() }
        .overlay { EdgeRing(progress: hasLanded ? 1 : 0, color: .watchGood) }
        .sensoryFeedback(.success, trigger: hasLanded)
        .task {
            withAnimation(.spring(duration: 0.7, bounce: 0.45)) { hasLanded = true }
            try? await Task.sleep(for: .seconds(3.5))
            if !Task.isCancelled { dismiss() }
        }
    }
}
