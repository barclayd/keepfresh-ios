import SwiftUI

extension View {
    /// Keeps buttons fixed at the bottom of a scrolling screen, clear of its rounded corners.
    func watchBottomBar(@ViewBuilder _ bar: () -> some View) -> some View {
        safeAreaBar(edge: .bottom, spacing: 0) {
            HStack(spacing: 9) { bar() }
                .padding(.horizontal, 20)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
    }
}
