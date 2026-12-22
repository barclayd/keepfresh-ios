import SwiftUI

/// One burst, drawn in a single canvas so it stays smooth on older watches.
struct ConfettiView: View {
    private struct Piece {
        let color: Color
        let start: Double
        let angle: Double
        let speed: Double
        let spin: Double
        let size: CGSize
        let isRound: Bool
    }

    private static let colors: [Color] = [
        .watchCritical, Color(watch: 0xFF9F45), .watchAttention, .watchGood, .watchFridge, Color(watch: 0xC79BFF),
    ]
    private static let duration = 2.6

    @State private var began = Date()
    @State private var isOver = false
    @State private var pieces = (0 ..< 44).map { index in
        Piece(
            color: colors[index % colors.count],
            start: .random(in: 0...0.18),
            angle: .random(in: -2.6 ... -0.54),
            speed: .random(in: 0.75...1.5),
            spin: .random(in: -9...9),
            size: CGSize(width: .random(in: 4...6), height: .random(in: 6...10)),
            isRound: index.isMultiple(of: 4))
    }

    var body: some View {
        TimelineView(.animation(paused: isOver)) { timeline in
            Canvas { context, size in
                let elapsed = timeline.date.timeIntervalSince(began)
                guard elapsed < Self.duration else { return }

                for piece in pieces where elapsed > piece.start {
                    let time = elapsed - piece.start
                    let drag = 1 - exp(-2.4 * time)
                    let x = size.width / 2 + cos(piece.angle) * piece.speed * size.width * 0.42 * drag
                    let y = size.height * 0.42
                        + sin(piece.angle) * piece.speed * size.height * 0.42 * drag
                        + size.height * 0.2 * time * time

                    var piecesContext = context
                    piecesContext.opacity = min(1, max(0, (Self.duration - elapsed) / 0.6))
                    piecesContext.translateBy(x: x, y: y)
                    piecesContext.rotate(by: .radians(piece.spin * time))
                    // Squashing one side makes a flat piece look as if it's tumbling.
                    piecesContext.scaleBy(x: 1, y: piece.isRound ? 1 : abs(cos(piece.spin * time * 1.3)))
                    let rect = CGRect(
                        x: -piece.size.width / 2,
                        y: -piece.size.height / 2,
                        width: piece.size.width,
                        height: piece.isRound ? piece.size.width : piece.size.height)
                    let path = piece.isRound ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 1.5)
                    piecesContext.fill(path, with: .color(piece.color))
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            began = Date()
            try? await Task.sleep(for: .seconds(Self.duration))
            isOver = true
        }
    }
}
