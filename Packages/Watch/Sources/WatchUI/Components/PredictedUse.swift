import SwiftUI

/// How much of something is likely to be eaten, going by what happened before. The iPhone marks it the same way.
struct PredictedUse: View {
    let percentage: Int

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "sparkles")
                .imageScale(.small)
                .foregroundStyle(Color.watchSparkle)
            Text(percentage, format: .percent)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText(value: Double(percentage)))
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Predicted use \(percentage)%")
    }
}
