import SwiftUI

/// The buttons along the bottom of a full-screen layout. Two share the width; one on its own stays small.
struct ButtonRow<Buttons: View>: View {
    let unit: CGFloat
    @ViewBuilder var buttons: Buttons

    var body: some View {
        Group(subviews: buttons) { buttons in
            HStack(spacing: 9 * unit) { buttons }
                .padding(.horizontal, (buttons.count == 1 ? 49 : 20) * unit)
        }
        .padding(.bottom, 14.5 * unit)
    }
}
