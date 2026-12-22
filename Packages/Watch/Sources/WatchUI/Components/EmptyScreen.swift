import SwiftUI

struct EmptyScreen<Action: View>: View {
    let title: String
    var titleColor: Color = .watchGreen
    let message: String
    @ViewBuilder var action: Action

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
    }

    private var content: some View {
        VStack(spacing: 4) {
            Image("Avocado", bundle: .module)
                .resizable()
                .scaledToFit()
                .frame(width: 72.scaled, height: 72.scaled)
                .accessibilityHidden(true)
            Text(title)
                .font(.shrikhand(22.scaled))
                .foregroundStyle(titleColor)
                .minimumScaleFactor(0.7)
                .lineLimit(2)
            Text(message)
                .watchFont(14)
                .foregroundStyle(Color.watchSecondary)
            action
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
    }
}

extension EmptyScreen where Action == EmptyView {
    init(title: String, titleColor: Color = .watchGreen, message: String) {
        self.init(title: title, titleColor: titleColor, message: message) { EmptyView() }
    }
}

/// Shown until the iPhone has handed over a sign-in for the first time.
struct NeedsPhoneScreen: View {
    var body: some View {
        EmptyScreen(
            title: "Nearly there",
            message: "Open KeepFresh on your iPhone to bring your kitchen over.")
    }
}
