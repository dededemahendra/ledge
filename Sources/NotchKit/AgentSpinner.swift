import SwiftUI

/// An agent at work, for who picked the spinner (2027-01-02, user's call: drawn
/// like the icons): eight strokes of the marker round a middle, no two alike,
/// lighting one after the other. Its own drawing, so it is not mistaken for a
/// GitHub run's ring. Under Reduce Motion it holds still.
struct AgentSpinner: View {
    let color: Color
    /// How many work, in the corner when more than one does.
    let count: Int?
    var size: CGFloat = 15
    let reduceMotion: Bool

    static let strokes = 8
    /// A stroke's width, as a part of the square's side.
    private static let width: CGFloat = 0.125
    /// One round, in seconds.
    static let period: Double = 1.1

    /// How bright a stroke is at `turn` (0..<1 of a round): full as the light
    /// reaches it, then fading until it comes round again.
    static func brightness(_ index: Int, turn: Double) -> Double {
        let behind = turn - Double(index) / Double(strokes)
        return 1 - 0.8 * (behind - behind.rounded(.down))
    }

    /// One stroke from near the middle outward, in a square of `side`.
    static func stroke(_ index: Int, side: CGFloat, isPlain: Bool = false) -> Path {
        let lean: [CGFloat] = [0.07, -0.09, 0.05, 0.1, -0.06, 0.08, -0.1, 0.04]
        let reach: [CGFloat] = [0.43, 0.4, 0.43, 0.39, 0.42, 0.43, 0.39, 0.43]
        let bow: [CGFloat] = [0.05, -0.04, -0.05, 0.04, 0.05, -0.05, 0.04, -0.04]
        let i = index % strokes, hand: CGFloat = isPlain ? 0 : 1
        let angle = CGFloat(i) * 2 * .pi / CGFloat(strokes) - .pi / 2
        func at(_ distance: CGFloat, _ angle: CGFloat) -> CGPoint {
            CGPoint(x: side * (0.5 + cos(angle) * distance), y: side * (0.5 + sin(angle) * distance))
        }
        let from = at(0.21, angle - lean[i] * hand), to = at(isPlain ? 0.42 : reach[i], angle + lean[i] * hand)
        var path = Path()
        path.move(to: from)
        path.addQuadCurve(to: to, control: CGPoint(x: (from.x + to.x) / 2 - sin(angle) * bow[i] * hand * side,
                                                   y: (from.y + to.y) / 2 + cos(angle) * bow[i] * hand * side))
        return path
    }

    var body: some View {
        let isPlain = Ink.shared.isPlain
        Group {
            if reduceMotion || !LoopingStrokes.isAvailable {
                Canvas { canvas, area in
                    for index in 0..<Self.strokes {
                        canvas.stroke(Self.stroke(index, side: area.width, isPlain: isPlain),
                                      with: .color(color.opacity(Self.brightness(index, turn: 0.95))),
                                      style: StrokeStyle(lineWidth: area.width * Self.width, lineCap: .round))
                    }
                }
            } else {
                LoopingStrokes(shape: .spokes, color: color, lineWidth: size * Self.width, period: Self.period, isPlain: isPlain)
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottomTrailing) {
            if let count, count > 1 {
                Text("\(count)")
                    .font(.system(size: 8, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(color)
                    .offset(x: 5, y: 4)
            }
        }
    }
}
