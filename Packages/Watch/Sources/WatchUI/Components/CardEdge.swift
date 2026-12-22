import SwiftUI

/// Progress round the edge of a card, starting from the middle of the top.
public struct CardEdge: View {
    private let progress: Double
    private let color: Color
    private let cornerRadius: CGFloat?

    /// Without a `cornerRadius` it follows the Smart Stack's own.
    public init(progress: Double, color: Color, cornerRadius: CGFloat? = nil) {
        self.progress = progress
        self.color = color
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        GeometryReader { card in
            let width: CGFloat = 4
            let corner = card.containerCornerInsets.topLeading.width
            let radius = (cornerRadius ?? (corner > 0 ? corner : 14.5)) - width / 2

            ZStack {
                EdgeRingShape(progress: 1, cornerRadius: radius)
                    .stroke(color.opacity(0.25), lineWidth: width)
                EdgeRingShape(progress: progress, cornerRadius: radius)
                    .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            .padding(width / 2)
        }
        .accessibilityHidden(true)
    }
}

public extension Image {
    /// The avocado from the app icon.
    static let avocado = Image("Avocado", bundle: .module)
    /// Small enough for the corner of a watch face, where watchOS refuses bigger pictures.
    static let avocadoSmall = Image("AvocadoSmall", bundle: .module)
    static let avocadoMedium = Image("AvocadoMedium", bundle: .module)
}
