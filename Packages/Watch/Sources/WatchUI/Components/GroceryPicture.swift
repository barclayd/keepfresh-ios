import SwiftUI
import WatchKitchen

/// The app's artwork for a kind of food, or a bag for anything that hasn't got any.
struct GroceryPicture: View {
    @Environment(KitchenStore.self) private var store
    @State private var image: CGImage?

    let icon: String?

    /// Pictures already on screen once, so rows don't flash as they scroll back in.
    private static var shown: [String: CGImage] = [:]

    init(_ icon: String?) {
        self.icon = icon
        _image = State(initialValue: icon.flatMap { Self.shown[$0] })
    }

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: icon == nil ? "bag" : "fork.knife")
                    .resizable()
                    .scaledToFit()
                    .fontWeight(.light)
                    .foregroundStyle(Color.watchOther.opacity(icon == nil ? 1 : 0.35))
                    .scaleEffect(0.6)
            }
        }
        .accessibilityHidden(true)
        .task(id: icon) {
            guard let icon else {
                image = nil
                return
            }
            if let shown = Self.shown[icon] {
                image = shown
                return
            }
            guard let picture = await store.pictures.picture(for: icon) else { return }
            Self.shown[icon] = picture
            image = picture
        }
    }
}
