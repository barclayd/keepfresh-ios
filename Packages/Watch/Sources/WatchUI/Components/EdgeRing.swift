import SwiftUI

/// Runs clockwise round the edge of the screen from twelve o'clock.
nonisolated struct EdgeRingShape: Shape {
    var progress: Double
    var cornerRadius: CGFloat

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let full = Path.screenEdge(in: rect, cornerRadius: cornerRadius)
        return progress >= 1 ? full : full.trimmedPath(from: 0, to: max(progress, 0))
    }
}

private extension Path {
    /// Apple's continuous corners, starting from the middle of the top edge so it can be trimmed from there.
    nonisolated static func screenEdge(in rect: CGRect, cornerRadius: CGFloat) -> Path {
        let radius = min(cornerRadius, min(rect.width, rect.height) / 2 / 1.528665)

        // Each corner is the same curve, given as distances from the corner along the edge arriving and the edge leaving.
        func corner(_ path: inout Path, at point: CGPoint, arriving: CGVector, leaving: CGVector) {
            func place(_ along: CGFloat, _ away: CGFloat) -> CGPoint {
                CGPoint(
                    x: point.x - arriving.dx * along * radius + leaving.dx * away * radius,
                    y: point.y - arriving.dy * along * radius + leaving.dy * away * radius)
            }
            path.addLine(to: place(1.528665, 0))
            path.addCurve(to: place(0.631494, 0.074911), control1: place(1.088493, 0), control2: place(0.868407, 0))
            path.addCurve(
                to: place(0.074911, 0.631494),
                control1: place(0.372824, 0.169060),
                control2: place(0.169060, 0.372824))
            path.addCurve(to: place(0, 1.528665), control1: place(0, 0.868407), control2: place(0, 1.088493))
        }

        let right = CGVector(dx: 1, dy: 0)
        let down = CGVector(dx: 0, dy: 1)
        let left = CGVector(dx: -1, dy: 0)
        let up = CGVector(dx: 0, dy: -1)

        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        corner(&path, at: CGPoint(x: rect.maxX, y: rect.minY), arriving: right, leaving: down)
        corner(&path, at: CGPoint(x: rect.maxX, y: rect.maxY), arriving: down, leaving: left)
        corner(&path, at: CGPoint(x: rect.minX, y: rect.maxY), arriving: left, leaving: up)
        corner(&path, at: CGPoint(x: rect.minX, y: rect.minY), arriving: up, leaving: right)
        path.closeSubpath()
        return path
    }
}

/// Time left on an item, or how much of the shop is done, drawn round the edge of the screen.
struct EdgeRing: View {
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    let progress: Double
    let color: Color

    var body: some View {
        GeometryReader { screen in
            let width: CGFloat = isLuminanceReduced ? 1.5 : 5.5
            let inset: CGFloat = 1.5 + width / 2
            let radius = max(screen.containerCornerInsets.topLeading.width - inset, 0)

            ZStack {
                EdgeRingShape(progress: 1, cornerRadius: radius)
                    .stroke(color.opacity(0.22), style: StrokeStyle(lineWidth: width))
                EdgeRingShape(progress: progress, cornerRadius: radius)
                    .stroke(
                        color.opacity(isLuminanceReduced ? 0.6 : 1),
                        style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            .padding(inset)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(.smooth(duration: 0.5), value: progress)
        .animation(.smooth(duration: 0.5), value: color)
    }
}
