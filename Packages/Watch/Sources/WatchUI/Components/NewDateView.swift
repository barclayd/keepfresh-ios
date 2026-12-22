import Extensions
import Models
import SwiftUI

/// What doing something to an item means for its date: the old one struck through above the new one.
struct NewDateView<Buttons: View>: View {
    let verb: LocalizedStringKey
    let item: InventoryItem
    let nameColor: Color
    /// Nil when the date stays as it is.
    let newDate: Date?
    /// Follows the time left, such as "3 days once open".
    let circumstance: String
    @ViewBuilder let buttons: Buttons

    var body: some View {
        let date = newDate ?? item.expiryDate
        let color = ConsumptionUrgency(expiringOn: date).watchColor

        GeometryReader { screen in
            let unit = screen.size.width / WatchScale.designWidth

            VStack(spacing: 0) {
                Text(
                    "\(Text(verb).foregroundStyle(Color.watchSecondary)) \(Text(item.product.displayName).foregroundStyle(nameColor))")
                    .font(.system(size: 16 * unit, weight: .bold, design: .rounded))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24 * unit)
                    .frame(maxHeight: 40 * unit)

                VStack(spacing: 0) {
                    if newDate != nil {
                        Text(item.expiryDate, format: .dateTime.day().month(.abbreviated))
                            .font(.system(size: 15 * unit, design: .rounded))
                            .strikethrough()
                            .foregroundStyle(Color.watchStruckOut)
                            .accessibilityLabel("Was \(item.expiryDate.formatted(date: .long, time: .omitted))")
                    }
                    Text(date, format: .dateTime.day().month(.abbreviated))
                        .font(.shrikhand(41 * unit))
                        .foregroundStyle(color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    HStack(spacing: 4) {
                        if newDate != nil {
                            Image(systemName: "sparkle")
                                .foregroundStyle(Color.watchSparkle)
                                .accessibilityHidden(true)
                        }
                        Text(newDate == nil ? "Date stays the same" : "\(date.time(.until).plainLabel) \(circumstance)")
                    }
                    .font(.system(size: max(14 * unit, 12), design: .rounded))
                    .foregroundStyle(Color.watchSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
                .frame(maxHeight: .infinity)
                .padding(.horizontal, 20 * unit)

                ButtonRow(unit: unit) { buttons }
            }
            .padding(.top, 54 * unit)
        }
        .ignoresSafeArea()
        .overlay { EdgeRing(progress: 1, color: color.opacity(0.6)) }
    }
}
