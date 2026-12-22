import Models
import SwiftUI

/// A place on half a row of buttons, which is too narrow for "Freezer" on the smallest watch.
struct PlaceButtonLabel: View {
    enum Meaning {
        case keptHere
        case moveHere
    }

    let place: StorageLocation
    let meaning: Meaning

    var body: some View {
        ViewThatFits(in: .horizontal) {
            iconAndName(size: 15)
            iconAndName(size: 13)
            switch meaning {
            case .keptHere:
                Text(place.rawValue).watchFont(13, .bold)
            case .moveHere:
                HStack(spacing: 6) {
                    Image(systemName: "arrow.right").imageScale(.small)
                    Image(systemName: place.icon).foregroundStyle(place.watchColor)
                }
            }
        }
        .padding(.horizontal, -5.scaled)
    }

    private func iconAndName(size: CGFloat) -> some View {
        HStack(spacing: 4) {
            Image(systemName: meaning == .moveHere ? "arrow.right" : place.icon)
                .imageScale(.small)
                .foregroundStyle(place.watchColor)
                .contentTransition(.symbolEffect(.replace))
            Text(place.rawValue)
        }
        .watchFont(size, .bold)
    }
}
