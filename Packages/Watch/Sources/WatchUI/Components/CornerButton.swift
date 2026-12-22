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
            button
                .labelStyle(.iconOnly)
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .tint(tint)
                // The system's own corner buttons don't grow with the text.
                .dynamicTypeSize(.large)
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
