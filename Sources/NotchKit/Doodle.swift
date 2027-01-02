import SwiftUI

/// An icon drawn by hand, for the settings (2026-12-30, user's call: "like claude
/// website draw icon") and the island (2027-01-02): one marker-weight line with round ends, corners and circles a
/// little off true, and one part filled flat. Drawn in a 24 × 24 square, by the
/// name of the SF Symbol each one stands in for; the shapes are Ledge's own.
public struct Doodle: Sendable {
    /// The part filled flat, under the line.
    var fill = Path()
    /// Everything the marker traces.
    var ink = Path()
    /// Traced too, one after the other as a level rises: waves, rays.
    var levels: [Path] = []
    /// How strongly the flat part is filled: 1 is solid.
    var wash: Double = 0.3

    static let side: CGFloat = 24
    static let lineWidth: CGFloat = 1.5

    // MARK: The hand

    private static func points(_ flat: [CGFloat]) -> [CGPoint] {
        stride(from: 0, to: flat.count - 1, by: 2).map { CGPoint(x: flat[$0], y: flat[$0 + 1]) }
    }

    /// Straight strokes, each bowed a hair, this way then that: no ruler.
    static func line(_ flat: [CGFloat], closed: Bool = false) -> Path {
        var points = points(flat)
        if closed { points.append(points[0]) }
        var path = Path()
        path.move(to: points[0])
        for i in 1..<points.count {
            let a = points[i - 1], b = points[i]
            let dx = b.x - a.x, dy = b.y - a.y
            let bow: CGFloat = i.isMultiple(of: 2) ? -0.045 : 0.045
            path.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2 - dy * bow, y: (a.y + b.y) / 2 + dx * bow))
        }
        if closed { path.closeSubpath() }
        return path
    }

    /// One smooth stroke through every point.
    static func curve(_ flat: [CGFloat], closed: Bool = false) -> Path {
        let points = points(flat), n = points.count
        func at(_ i: Int) -> CGPoint { closed ? points[(i + n) % n] : points[min(max(i, 0), n - 1)] }
        var path = Path()
        path.move(to: points[0])
        for i in 0..<(closed ? n : n - 1) {
            let p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2)
            path.addCurve(to: p2,
                          control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                          control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        if closed { path.closeSubpath() }
        return path
    }

    /// A circle as a hand makes it. `turn` starts the wobble elsewhere, so two
    /// circles in one drawing are not the same circle.
    static func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, turn: Int = 0) -> Path {
        let phase = CGFloat(turn)
        var flat: [CGFloat] = []
        for i in 0..<10 {
            let angle = CGFloat(i) * .pi / 5
            let reach = r * (1 + 0.025 * cos(2 * angle + phase) + 0.018 * cos(3 * angle + 2 * phase))
            flat += [x + cos(angle) * reach, y + sin(angle) * reach]
        }
        return curve(flat, closed: true)
    }

    /// A screen or a phone: four bowed sides, round corners, none quite square.
    static func box(_ left: CGFloat, _ top: CGFloat, _ right: CGFloat, _ bottom: CGFloat, corner r: CGFloat) -> Path {
        let corners = points([left + 0.15, top + 0.1, right - 0.1, top - 0.1, right + 0.1, bottom - 0.1, left - 0.1, bottom + 0.1])
        let along: [(CGFloat, CGFloat)] = [(1, 0), (0, 1), (-1, 0), (0, -1)]
        let bow: [CGFloat] = [-0.3, 0.2, -0.2, 0.25]
        var path = Path()
        path.move(to: CGPoint(x: corners[0].x + r, y: corners[0].y))
        for i in 0..<4 {
            let a = corners[i], b = corners[(i + 1) % 4], d = along[i], next = along[(i + 1) % 4]
            path.addQuadCurve(to: CGPoint(x: b.x - d.0 * r, y: b.y - d.1 * r),
                              control: CGPoint(x: (a.x + b.x) / 2 - d.1 * bow[i], y: (a.y + b.y) / 2 + d.0 * bow[i]))
            path.addQuadCurve(to: CGPoint(x: b.x + next.0 * r, y: b.y + next.1 * r), control: b)
        }
        path.closeSubpath()
        return path
    }

    /// `parts` traced; `filled` traced too, over its flat fill.
    init(filled: [Path] = [], _ parts: [Path] = [], levels: [Path] = [], wash: Double = 0.3) {
        self.levels = levels
        self.wash = wash
        for path in filled { fill.addPath(path); ink.addPath(path) }
        for path in parts { ink.addPath(path) }
    }

    // MARK: The drawings

    public static func named(_ symbol: String) -> Doodle? { all[symbol] ?? island[symbol] }

    private static let check = line([8, 12.4, 10.9, 15.3, 16.2, 8.9])

    static let all: [String: Doodle] = [
        // The sidebar
        "gearshape.fill": gear,
        "rectangle.topthird.inset.filled": Doodle(
            filled: [curve([7.6, 4.6, 7.8, 8.2, 9.2, 9.7, 12, 9.9, 15, 9.7, 16.3, 8.2, 16.4, 4.5])],
            [box(2.7, 4.5, 21.3, 19.5, corner: 2.4)]),
        "music.note": Doodle(
            filled: [ring(6.4, 17.8, 2.9), ring(17.2, 16, 2.9, turn: 3)],
            [line([9.2, 17.4, 9, 5.6, 20.2, 3.4, 20, 15.6]), line([9.1, 9.6, 20, 7.4])]),
        "calendar": Doodle(
            filled: [line([3.3, 5.4, 20.6, 5.1, 20.8, 10, 3.2, 10.2], closed: true)],
            [line([3.2, 10.2, 3.5, 20.4, 20.5, 20.7, 20.8, 10]), line([7.9, 2.9, 8, 7]), line([16.2, 2.7, 16, 6.9]),
             line([7.6, 14, 9.2, 14]), line([14.6, 13.9, 16.4, 14]), line([7.7, 17.2, 9.3, 17.1])]),
        "arrow.triangle.branch": Doodle(
            filled: [ring(17.6, 6.8, 2.7, turn: 2)],
            [ring(6.6, 5, 2.6), ring(6.4, 19, 2.6, turn: 5), line([6.6, 7.7, 6.4, 16.3]),
             curve([17.5, 9.6, 16.6, 12, 13.4, 13.1, 9.4, 13.5, 6.6, 15.4])]),
        "asterisk": Doodle([
            line([12.1, 2.8, 11.9, 21.3]), line([3.9, 7.6, 20.2, 16.5]), line([20, 7.2, 4, 16.9]),
            line([7.8, 4.7, 16.4, 19.4]), line([2.8, 12.3, 21.2, 11.8]), line([16.4, 4.5, 7.7, 19.6])]),
        "hand.raised.fill": Doodle(
            filled: [curve([7.2, 13.8, 7, 6.6, 8, 5.4, 9.2, 6.6, 9.5, 10.6, 9.7, 4, 10.9, 2.7, 12.1, 4, 12.3, 10.3, 12.8, 4.7, 13.9, 3.6,
                            15, 4.9, 15, 11, 15.8, 7.6, 16.9, 6.8, 17.8, 8, 17.6, 15.4, 15.9, 19.8, 12.4, 21.4, 8.6, 20.2, 5.8, 16.6,
                            3.5, 13.2, 3.9, 11.9, 5.4, 12], closed: true)]),
        "info.circle.fill": Doodle(
            filled: [ring(12, 12, 9.2)],
            [line([10.6, 10.9, 12.2, 10.7, 12, 16.6]), line([12.1, 7.3, 12.2, 7.5])]),

        // General and Island
        "power": Doodle([line([12.1, 2.9, 11.9, 11.4]),
                         curve([7.4, 5.8, 4.4, 9.2, 4, 13.6, 6.4, 18.2, 11.4, 20.7, 16.8, 19.3, 19.9, 15, 19.8, 9.8, 16.8, 5.9])]),
        "cursorarrow.rays": Doodle(
            filled: [line([9.4, 9.2, 20.8, 13.4, 15.9, 15.7, 13.8, 20.8], closed: true)],
            [line([9.2, 2.6, 9.3, 5]), line([2.6, 9.5, 5, 9.4]), line([4.4, 4.6, 6.1, 6.2]), line([14.3, 4.5, 12.8, 6]),
             line([4.7, 14.1, 6.1, 12.8])]),
        "arrow.down.circle.fill": Doodle(
            filled: [ring(12, 12, 9.2, turn: 3)],
            [line([12.1, 7, 11.9, 16.6]), line([8, 12.9, 11.9, 16.8, 16.1, 12.7])]),
        "speaker.wave.2.fill": Doodle(
            filled: [line([2.7, 9.2, 6.7, 9, 12, 4.4, 12.2, 19.7, 6.8, 15.2, 2.8, 15], closed: true)],
            [curve([15.4, 9, 16.6, 12, 15.3, 15.2]), curve([18.6, 6.2, 21.1, 12, 18.4, 18])]),
        "capslock.fill": Doodle(
            filled: [line([12, 2.9, 20.8, 11.7, 16.2, 11.9, 16.1, 15.9, 7.9, 16.1, 7.8, 11.8, 3.1, 11.9], closed: true)],
            [line([7.8, 20.5, 16.3, 20.3])]),
        "battery.100percent.bolt": Doodle(
            filled: [line([11.9, 7.6, 6.9, 12.8, 10.3, 12.9, 9.3, 16.6, 14.4, 11.3, 11, 11.1], closed: true)],
            [box(2.2, 6, 19, 18, corner: 2.4),
             line([21.8, 10.2, 21.9, 13.9])]),
        "battery.25percent": Doodle(
            filled: [line([4.9, 8.8, 8.3, 8.7, 8.2, 15.3, 4.8, 15.4], closed: true)],
            [box(2.2, 6, 19, 18, corner: 2.4),
             line([21.8, 10.2, 21.9, 13.9])]),
        "headphones": Doodle(
            filled: [curve([3.2, 14.2, 5.2, 13.5, 7.3, 14.4, 7.7, 17.6, 7, 20.4, 4.9, 20.7, 3.2, 19.4], closed: true),
                     curve([20.9, 14.1, 18.7, 13.6, 16.7, 14.5, 16.4, 17.5, 17, 20.3, 19.2, 20.6, 20.8, 19.3], closed: true)],
            [curve([3.2, 15, 3.2, 10.6, 5.6, 6, 11.8, 3.5, 18.2, 5.7, 20.9, 10.4, 20.9, 15])]),
        "moon.fill": Doodle(
            filled: [curve([10.2, 3.2, 8.5, 7.4, 9.6, 12.4, 14, 15.6, 20.6, 14.9, 18, 19, 12.8, 21, 7, 19.4, 3.4, 14.8, 3.8, 8.6, 6.6, 5], closed: true)],
            [line([16.6, 4, 16.7, 7.4]), line([14.9, 5.8, 18.4, 5.6])]),
        "timer": Doodle(
            filled: [ring(12, 13.4, 8, turn: 1)],
            [line([12, 13.5, 15.2, 10.2]), line([9.6, 2.5, 14.4, 2.4]), line([12, 2.6, 12.1, 5.2]), line([18.8, 5.6, 20.2, 6.9])]),
        "phone.fill": Doodle(
            filled: [curve([4.2, 4.4, 7.2, 2.9, 8.5, 4.2, 10, 8, 9.2, 9.6, 7.6, 11, 9.4, 14.2, 13, 16.6, 14.6, 14.9, 16.2, 14.2,
                            20, 16, 21, 17.4, 19.4, 20.2, 16.6, 21.1, 10.4, 18.7, 5.2, 13.2, 3, 7.4], closed: true)]),
        "terminal": Doodle(
            filled: [box(2.6, 4.2, 21.4, 19.7, corner: 2.4)],
            [line([6.7, 8.6, 10, 11.7, 6.6, 15.2]), line([12.4, 15.4, 17, 15.3])]),
        "arrow.down.circle": Doodle(
            filled: [box(4.2, 16.4, 19.8, 20.2, corner: 1.6)],
            [line([12, 3.4, 12.1, 13.6]),
             line([7.6, 9.6, 12.1, 13.9, 16.5, 9.5]),
             line([3.8, 15.6, 4, 20.4, 20.1, 20.3, 20.2, 15.5])]),
        "pencil": Doodle([line([4, 20, 5.2, 15.4, 16.2, 4.2, 19.8, 7.8, 8.6, 18.8], closed: true), line([13.8, 6.8, 17.4, 10.3])]),
        "text.aligncenter": Doodle([line([3, 5.5, 21, 5.4]), line([6.5, 10, 17.6, 10.1]), line([3.4, 14.6, 20.6, 14.5]), line([8, 19, 16, 19.1])]),
        "lightbulb.fill": Doodle(
            filled: [curve([12, 2.9, 17, 4.8, 18.6, 9.4, 16.6, 13.4, 15, 16.5, 9, 16.6, 7.4, 13.4, 5.4, 9.4, 7, 4.8], closed: true)],
            [line([9.4, 19.2, 14.7, 19.1]), line([10.6, 21.5, 13.5, 21.4])]),
        "textformat.size": Doodle([
            line([2.8, 19.4, 8.6, 4.6, 14, 19.5]), line([4.9, 14.4, 12, 14.3]),
            line([16, 19.4, 18.7, 11.6, 21.5, 19.3]), line([17, 16.8, 20.4, 16.7])]),
        "text.line.last.and.arrowtriangle.forward": Doodle(
            filled: [line([3.4, 14.4, 7.6, 17, 3.5, 19.6], closed: true)],
            [line([3.2, 6, 20.8, 5.9]), line([3.3, 10.8, 20.6, 10.9]), line([11, 17, 20.7, 16.9])]),
        "arrow.uturn.backward": Doodle([
            line([7.4, 4.2, 3, 8.6, 7.5, 12.9]),
            curve([3.4, 8.6, 13.6, 8.5, 18.6, 9.8, 20.7, 13.7, 18.8, 17.9, 13.8, 19.4, 9.2, 19.4])]),
        "text.below.photo.fill": Doodle(
            filled: [box(4, 3.4, 20, 12.2, corner: 2)],
            [line([4, 16.3, 20, 16.2]), line([4.1, 20.2, 14.2, 20.1])]),
        "dock.rectangle": Doodle(
            filled: [line([7.4, 15.6, 16.7, 15.5])],
            [box(2.7, 4.5, 21.3, 19.5, corner: 2.4), line([9.4, 12, 14.7, 11.9])]),
        "quote.bubble.fill": Doodle(
            filled: [line([6.9, 8.2, 17.2, 8.1]), line([7, 11.7, 13.6, 11.6])],
            [box(2.8, 4, 21.2, 16, corner: 3.2),
             line([7.4, 16.1, 7.2, 20.2, 11.6, 16.2])]),
        "arrow.clockwise": Doodle(
            filled: [ring(12, 12.4, 3)],
            [curve([17.9, 7.2, 14.6, 4.7, 10.2, 4.5, 6, 7.1, 4.1, 11.6, 5.2, 16.3, 8.9, 19.6, 13.9, 20, 18.2, 17.4, 20, 13.4]),
             line([18.4, 3.4, 18.1, 7.5, 14, 7.3])]),
        "chart.bar.fill": Doodle(
            filled: [box(2.6, 9, 13.6, 15.2, corner: 2)],
            [box(2.6, 8.9, 21.4, 15.3, corner: 2.6)]),
        "iphone": Doodle(
            filled: [box(6, 2.6, 18, 21.4, corner: 2.6)],
            [line([10.3, 5.6, 13.8, 5.5])]),
        "lock.fill": Doodle(
            filled: [line([4.6, 10.9, 19.3, 10.6, 19.6, 20.6, 4.4, 20.9], closed: true)],
            [curve([7.7, 10.7, 7.6, 6.8, 9.3, 3.9, 12.2, 3, 15, 4, 16.5, 6.9, 16.4, 10.5]), line([12, 14.4, 12.1, 17])]),

        // Media and Calendar
        "waveform": Doodle([line([3, 10.4, 3.1, 13.8]), line([7.5, 7, 7.4, 17.2]), line([12.1, 3, 11.9, 21]),
                            line([16.5, 7.8, 16.6, 16.4]), line([21, 10, 20.9, 14])]),
        "pawprint.fill": Doodle(
            filled: [curve([12, 11.6, 15.2, 13.2, 17.8, 17.4, 16.6, 20.4, 13.8, 20.2, 12, 19.6, 9.8, 20.4, 7.1, 20.2, 6.3, 17.2, 8.9, 13], closed: true)],
            [ring(4.4, 11.4, 1.8), ring(9, 5.8, 2, turn: 2), ring(15.2, 5.7, 2, turn: 5), ring(19.7, 11.2, 1.8, turn: 3)]),
        "bell.badge.fill": Doodle(
            filled: [curve([3.8, 17.6, 5.8, 14.8, 6.2, 9.4, 8.4, 5.4, 12, 4.1, 15.8, 5.5, 17.8, 9.6, 18.1, 14.7, 20.3, 17.4, 12, 17.9], closed: true)],
            [curve([9.6, 20.4, 12, 21.6, 14.5, 20.2]), line([18.9, 3, 20.4, 1.9]), line([20.6, 6.2, 22.2, 6])]),
        "checklist": Doodle(
            filled: [ring(5.4, 17.6, 2.4)],
            [line([2.9, 6.6, 4.9, 8.7, 8.4, 4.2]), line([12, 6.7, 21, 6.4]), line([12, 17.5, 20.8, 17.7])]),

        // GitHub and Agents
        "key.fill": Doodle(
            filled: [ring(7.4, 15.8, 4.6)],
            [line([10.8, 12.5, 20, 3.4]), line([16, 7.4, 19.2, 10.4]), line([18.8, 4.6, 21.4, 7.2])]),
        "circle.dotted": dashes(count: 8, sweep: 0.3),
        "checkmark.circle.fill": Doodle(filled: [ring(12, 12, 9.2, turn: 5)], [check]),
        "bubble.left.fill": Doodle(
            filled: [curve([12.4, 3.4, 18.6, 5.2, 21.2, 10.6, 19.4, 16.2, 13.4, 18.7, 8.8, 18.2, 3.6, 20.6, 5, 16.2, 2.9, 10.9, 6, 5.4], closed: true)],
            [curve([7.6, 11.9, 9.4, 10.2, 10.6, 12, 12.4, 10.2, 13.7, 12, 16, 10.4])]),
        "arrow.triangle.merge": Doodle(
            filled: [ring(17.6, 14.8, 2.7, turn: 2)],
            [ring(6.6, 5, 2.6), ring(6.4, 19, 2.6, turn: 5), line([6.6, 7.7, 6.4, 16.3]),
             curve([6.7, 7.8, 7.8, 11.4, 11, 13.9, 14.8, 14.7])]),
        "eye.fill": Doodle(
            filled: [ring(12, 12, 3.4)],
            [curve([2.3, 12.2, 5.8, 7.8, 11.8, 5.5, 18, 7.6, 21.7, 11.9, 18.2, 16.3, 12.1, 18.5, 6, 16.5], closed: true)]),
        "play.circle.fill": Doodle(
            filled: [line([9.6, 7.8, 16.6, 11.8, 9.8, 16.4], closed: true)], [ring(12, 12, 9.2, turn: 6)]),
        "exclamationmark.triangle.fill": Doodle(
            filled: [line([12.1, 3.2, 21.6, 20.2, 2.5, 20.5], closed: true)],
            [line([12.1, 9.4, 11.9, 14]), line([12, 17.1, 12.1, 17.3])]),

        // Permissions and About
        "accessibility": Doodle(
            filled: [ring(12, 4.8, 2.2)],
            [curve([3.6, 9.2, 8, 10.4, 12, 10.5, 16.2, 10.3, 20.5, 8.9]), line([12, 10.6, 11.9, 14.4]),
             line([7.6, 21.2, 11.9, 14.3, 16.6, 21])]),
        "externaldrive.fill": Doodle(
            filled: [line([2.8, 13.2, 21.2, 13, 21, 19.4, 3, 19.6], closed: true)],
            [line([2.8, 13.2, 6.2, 5, 17.9, 4.8, 21.2, 13]), line([16.4, 16.3, 17.8, 16.2]), line([6.2, 16.4, 11, 16.3])]),
        "rectangle.dashed.badge.record": Doodle(
            filled: [ring(12, 12, 3.6)],
            [curve([2.9, 8.4, 3, 5.4, 4, 4.5, 7.4, 4.6]), curve([16.6, 4.4, 20, 4.5, 21, 5.4, 21.1, 8.3]),
             curve([21.1, 15.8, 21, 18.7, 20, 19.5, 16.7, 19.5]), curve([7.3, 19.7, 4, 19.5, 3, 18.7, 2.8, 15.7])]),
        "chevron.left.forwardslash.chevron.right": Doodle(
            [line([7, 6.8, 2.4, 12.1, 7.2, 17.3]), line([17, 6.6, 21.6, 11.8, 16.9, 17.2]), line([13.9, 4.4, 10.2, 19.7])]),

        // So that no two menus or rows share one (2027-01-02)
        "cpu.fill": Doodle(
            filled: [box(9, 9, 15, 15, corner: 1)],
            [box(5.4, 5.4, 18.6, 18.6, corner: 2),
             line([9, 2.4, 9.1, 5.2]), line([15, 2.3, 14.9, 5.2]), line([9.1, 18.8, 9, 21.6]), line([14.9, 18.8, 15, 21.7]),
             line([2.4, 9, 5.2, 9.1]), line([2.3, 15, 5.2, 14.9]), line([18.8, 9.1, 21.6, 9]), line([18.8, 14.9, 21.7, 15])]),
        "checkmark.shield.fill": Doodle(
            filled: [curve([12, 2.7, 15.6, 4.7, 20, 5.5, 20, 11.4, 17.4, 17.2, 12.1, 21.3, 6.7, 17.3, 4, 11.5, 4, 5.6, 8.4, 4.8], closed: true)],
            [line([8.3, 12, 11, 14.8, 15.9, 8.8])]),
        "music.note.list": Doodle(
            filled: [ring(14.4, 18, 2.6)],
            [line([17, 17.6, 16.9, 7.6, 21.2, 9.6]), line([2.9, 5.2, 13, 5]), line([2.8, 10.4, 12.9, 10.5]), line([2.9, 15.7, 8.8, 15.5])]),
        "arrow.up.left.and.arrow.down.right": Doodle([
            line([10.2, 10.3, 3.8, 3.7]), line([3.6, 9, 3.7, 3.6, 9.2, 3.7]),
            line([13.8, 13.7, 20.2, 20.3]), line([20.4, 15, 20.3, 20.4, 14.8, 20.3])]),
        "arrowshape.turn.up.right.fill": Doodle(
            filled: [line([13.2, 4.2, 21.3, 10.6, 13.4, 17.2], closed: true)],
            [curve([13.2, 10.7, 8.4, 11, 4.6, 14, 3, 19.8])]),
        "mic.slash.fill": Doodle(
            filled: [box(8.8, 2.8, 15.2, 13.8, corner: 3)],
            [curve([5.2, 11.2, 6.8, 15.6, 12, 17.6, 17.2, 15.6, 18.8, 11]), line([12, 17.7, 12.1, 21.2]), line([3.4, 3.6, 20.6, 20.6])]),
        "magnifyingglass": Doodle(
            filled: [ring(10.2, 10.2, 6.8, turn: 2)],
            [line([15.3, 15.2, 21, 21])]),
        "shippingbox.fill": Doodle(
            filled: [line([3.2, 7.4, 12, 11.8, 12.1, 21.4, 3.3, 16.8], closed: true)],
            [line([3.2, 7.4, 12, 2.8, 20.8, 7.3, 12, 11.8]), line([20.8, 7.3, 20.7, 16.9, 12.1, 21.4]), line([7.5, 5.2, 16.3, 9.6])]),
        "hourglass": Doodle(
            filled: [line([7.4, 20.6, 12, 15.2, 16.7, 20.5], closed: true)],
            [line([5, 3.2, 19, 3]), line([4.9, 20.8, 19.1, 20.9]),
             curve([6.9, 3.2, 7.2, 7.6, 11.2, 12, 7.2, 16.4, 6.8, 20.7]), curve([17.1, 3.1, 16.8, 7.6, 12.8, 12, 16.8, 16.3, 17.2, 20.8])]),
        "calendar.badge.clock": Doodle(
            filled: [ring(16.9, 16.9, 4.6, turn: 2)],
            [line([9.6, 19.6, 3.4, 19.4, 3.2, 5, 19.3, 4.8, 19.4, 9.6]), line([3.2, 9.4, 19.3, 9.3]),
             line([7.6, 2.7, 7.7, 6.5]), line([14.9, 2.6, 14.8, 6.4]), line([16.9, 14.4, 16.8, 17.1, 18.8, 17.9])]),
        "calendar.badge.checkmark": Doodle(
            filled: [line([3.2, 9.8, 20.8, 9.7, 20.5, 20.7, 3.5, 20.4], closed: true)],
            [line([3.2, 9.8, 3.3, 5.1, 20.6, 4.9, 20.8, 9.7]), line([7.9, 2.7, 8, 6.9]), line([16.2, 2.6, 16, 6.8]),
             line([8.4, 15.3, 11, 17.7, 15.8, 12.7])]),
        "switch.2": Doodle(
            filled: [ring(16.9, 7, 2.5), ring(7.1, 17, 2.5, turn: 3)],
            [box(2.8, 3, 21.2, 11, corner: 3.9), box(2.8, 13, 21.2, 21, corner: 3.9)]),
        "hammer.fill": Doodle(
            filled: [line([7.2, 4, 15.4, 3.6, 20.4, 7.4, 18.6, 9.6, 15.6, 8.7, 7.4, 9.2], closed: true)],
            [line([10.2, 9.2, 10, 21, 13.3, 21.1, 13.4, 9]), line([7.2, 4.8, 4, 4.6, 4.1, 8.7, 7.3, 8.5])]),
        "paintbrush.fill": Doodle(
            filled: [curve([9.6, 13.2, 12, 15.4, 11.2, 19, 7.4, 20.9, 2.9, 20.3, 5, 18.2, 5.6, 14.9], closed: true)],
            [line([9.4, 12.9, 19, 3.2, 21, 5.2, 12, 15.2])]),
        "flag.fill": Doodle(
            filled: [curve([5.2, 4.4, 9, 3.3, 13, 4.9, 19.8, 4, 17.6, 8.8, 19.9, 13.4, 13, 14.3, 9, 12.8, 5.3, 13.9], closed: true)],
            [line([5.1, 2.8, 5.3, 21.3])]),
        "app.dashed": Doodle([
            curve([3, 8.6, 3.2, 4.8, 4.8, 3.2, 8.6, 3]), curve([15.4, 3, 19.2, 3.2, 20.8, 4.8, 21, 8.6]),
            curve([21, 15.4, 20.8, 19.2, 19.2, 20.8, 15.4, 21]), curve([8.6, 21, 4.8, 20.8, 3.2, 19.2, 3, 15.4])]),
    ]

    private static let gear: Doodle = {
        var flat: [CGFloat] = []
        let nudge: [CGFloat] = [0, 0.35, -0.2, 0.25, -0.3, 0.1, 0.3, -0.15]
        for i in 0..<8 {
            let middle = CGFloat(i) * .pi / 4 + 0.12 + nudge[i] * 0.12
            for (offset, reach) in [(-0.25, 7.0), (-0.17, 9.6), (0.17, 9.7), (0.25, 7.1)] as [(CGFloat, CGFloat)] {
                let r = reach + nudge[i]
                flat += [12 + cos(middle + offset) * r, 12 + sin(middle + offset) * r]
            }
        }
        var gear = Doodle(filled: [line(flat, closed: true)], [ring(12, 12, 2.9, turn: 2)])
        // The hole shows through.
        gear.fill.addPath(ring(12, 12, 2.9, turn: 2))
        return gear
    }()

    private static func dashes(count: Int, sweep: CGFloat) -> Doodle {
        var arcs: [Path] = []
        for i in 0..<count {
            let even = i.isMultiple(of: 2)
            let start: CGFloat = CGFloat(i) * 2 * .pi / CGFloat(count) + (even ? 0.08 : -0.05)
            let r: CGFloat = even ? 9.2 : 8.8
            var flat: [CGFloat] = []
            for step in [start, start + sweep / 2, start + sweep] {
                flat += [12 + cos(step) * r, 12 + sin(step) * r]
            }
            arcs.append(curve(flat))
        }
        return Doodle(arcs)
    }
}

/// A doodle fitted to its square: the line in `style`, and the fill a lighter
/// wash of it. A sidebar tints its icons with the accent, so the settings pass
/// `Color.primary`, which does not take the tint.
public struct DoodleView: View {
    let doodle: Doodle
    let size: CGFloat
    let style: AnyShapeStyle
    let thinnest: CGFloat
    let level: Double?

    public init(doodle: Doodle, size: CGFloat, style: AnyShapeStyle = AnyShapeStyle(Color.primary),
                thinnest: CGFloat = 0, level: Double? = nil) {
        self.doodle = doodle
        self.size = size
        self.style = style
        self.thinnest = thinnest
        self.level = level
    }

    /// Whether a level lights the part at `index` of `count`.
    static func isLit(_ index: Int, of count: Int, level: Double?) -> Bool {
        guard let level else { return true }
        return level > Double(index) / Double(count)
    }

    public var body: some View {
        let scale = size / Doodle.side
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        let marker = StrokeStyle(lineWidth: max(Doodle.lineWidth * scale, thinnest), lineCap: .round, lineJoin: .round)
        ZStack {
            if doodle.wash == 1 {
                // One shape: a line over its own fill shows as an edge in a
                // colour that is not quite opaque.
                doodle.fill.applying(transform)
                    .union(doodle.ink.applying(transform).strokedPath(marker))
                    .fill(style)
            } else {
                doodle.fill.applying(transform)
                    .fill(style, style: FillStyle(eoFill: true))
                    .opacity(doodle.wash)
                doodle.ink.applying(transform)
                    .stroke(style, style: marker)
            }
            ForEach(doodle.levels.indices, id: \.self) { index in
                doodle.levels[index].applying(transform)
                    .stroke(style, style: marker)
                    .opacity(Self.isLit(index, of: doodle.levels.count, level: level) ? 1 : 0.3)
            }
        }
        .frame(width: size, height: size)
    }
}
