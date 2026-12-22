import Extensions
import Models
import SwiftUI

/// The days left on an item, small enough to sit at the end of a row.
struct CountdownRing: View {
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @ScaledMetric private var textScale: CGFloat = 1

    let item: InventoryItem

    var body: some View {
        let color = item.consumptionUrgency.watchColor
        let time = item.expiryDate.time(.until)

        ZStack {
            Circle().stroke(color.opacity(0.22), lineWidth: 3)
            Circle()
                .trim(from: 0, to: item.timeLeft())
                .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(time.shortLabel)
                .font(.system(size: 13 * min(textScale, 1.2), weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 5)
        }
        .frame(width: 33, height: 33)
        .opacity(isLuminanceReduced ? 0.7 : 1)
        .accessibilityHidden(true)
    }
}
