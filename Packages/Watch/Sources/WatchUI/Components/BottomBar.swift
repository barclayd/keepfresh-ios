import SwiftUI

extension View {
    /// Keeps a button fixed at the bottom of a scrolling screen, down between its rounded corners.
    func watchBottomBar(@ViewBuilder _ bar: () -> some View) -> some View {
        safeAreaBar(edge: .bottom, spacing: 0) {
            HStack { bar() }
                .padding(.horizontal, 33.scaled)
                .padding(.bottom, CGFloat(14.5).scaled)
        }
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .ignoresSafeArea(.container, edges: .bottom)
    }
}
