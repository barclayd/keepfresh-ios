import SwiftUI

/// A big number with − and + either side, which the crown turns too.
struct AdjusterCanvas<Title: View, Number: View, Caption: View, Buttons: View>: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    @ViewBuilder var title: Title
    @ViewBuilder var number: Number
    @ViewBuilder var caption: Caption
    @ViewBuilder var buttons: Buttons

    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { screen in
            let unit = screen.size.width / WatchScale.designWidth

            VStack(spacing: 0) {
                title
                    .font(.system(size: 16 * unit, weight: .bold, design: .rounded))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: 36 * unit)
                    .padding(.horizontal, 26 * unit)

                HStack(spacing: 0) {
                    button("minus", by: -step)
                    number
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity)
                    button("plus", by: step)
                }
                .padding(.horizontal, 15 * unit)
                .frame(maxHeight: .infinity)

                caption
                    .font(.system(size: max(14 * unit, 12), design: .rounded))
                    .foregroundStyle(Color.watchSecondary)
                    .lineLimit(1)

                HStack(spacing: 9 * unit) { buttons }
                    .padding(.horizontal, 20 * unit)
            }
            .padding(.top, 50 * unit)
            .padding(.bottom, 14.5 * unit)
        }
        .ignoresSafeArea()
        .focusable()
        .focused($isFocused)
        .digitalCrownRotation(
            $value,
            from: range.lowerBound,
            through: range.upperBound,
            by: step,
            sensitivity: .low,
            isContinuous: false,
            isHapticFeedbackEnabled: false)
        .sensoryFeedback(trigger: value) { old, new in
            // The crown reports positions between steps; only a whole step is worth feeling.
            guard rounded(old) != rounded(new) else { return nil }
            return new > old ? .increase : .decrease
        }
        .onAppear { isFocused = true }
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: change(by: step)
            case .decrement: change(by: -step)
            @unknown default: break
            }
        }
    }

    private func rounded(_ value: Double) -> Double {
        (value / step).rounded() * step
    }

    private func change(by amount: Double) {
        withAnimation(.snappy) {
            value = min(max(rounded(value) + amount, range.lowerBound), range.upperBound)
        }
    }

    private func button(_ symbol: String, by amount: Double) -> some View {
        Button { change(by: amount) } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 35, height: 35)
                .background(Color.watchButton, in: .circle)
                .overlay { Circle().strokeBorder(Color.watchHairline, lineWidth: 0.75) }
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(amount < 0 ? "Less" : "More")
    }
}
