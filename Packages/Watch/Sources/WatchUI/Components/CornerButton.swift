import SwiftUI

/// The round buttons either side of the time.
struct CornerButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    var tint: Color?
    var foreground: Color = .white
    let action: () -> Void

    var body: some View {
        if let tint {
            button.buttonStyle(.glassProminent).tint(tint)
        } else {
            button
        }
    }

    private var button: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .foregroundStyle(foreground)
        }
    }
}

extension View {
    /// A title in the KeepFresh typeface.
    func watchTitle(_ title: String, color: Color = .white) -> some View {
        navigationTitle {
            Text(title)
                .font(.shrikhand(16))
                .foregroundStyle(color)
        }
    }
}
