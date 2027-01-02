import SwiftUI

/// A circle as the icons' marker draws one (2027-01-02, user's call: the GitHub
/// rings in the drawn style too), trimmed from `start` for `length` of a turn,
/// clockwise from the top. An arc runs along the one drawn line, past its seam too.
struct HandArc: Shape {
    var start: Double = 0
    var length: Double = 1

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(start, length) }
        set { start = newValue.first; length = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let whole = Self.loop(in: rect)
        guard length < 1 else { return whole }
        guard length > 0 else { return Path() }
        let from = start - start.rounded(.down), to = from + length
        var path = whole.trimmedPath(from: from, to: min(to, 1))
        if to > 1 { path.addPath(whole.trimmedPath(from: 0, to: to - 1)) }
        return path
    }

    /// Further off true than `Doodle.ring`: at 14 pt that one reads as a compass's.
    static func loop(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        var flat: [CGFloat] = []
        for i in 0..<12 {
            let angle = CGFloat(i) * .pi / 6 - .pi / 2
            let reach = radius * (0.98 + 0.035 * cos(2 * angle + 0.7) + 0.02 * cos(3 * angle + 2))
            flat += [rect.midX + cos(angle) * reach, rect.midY + sin(angle) * reach]
        }
        return Doodle.curve(flat, closed: true)
    }
}

/// A line across as the marker draws one without a ruler (2027-01-02, user's
/// call: one slight bow read as a printed bar, a wave every 22 pt as a
/// squiggle): a long, low, uneven drift about the middle. `end` draws only that much of the same line, so a bar's fill lies
/// on its track. The wave may reach a point past a low frame.
struct HandStroke: Shape {
    var end: Double = 1
    /// Where in the hand's wobble it starts, so neighbours differ.
    var turn = 0
    var swing: CGFloat = 0.75

    var animatableData: Double {
        get { end }
        set { end = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard end > 0 else { return Path() }
        // Inside its room by the marker's round ends.
        let inset = min(1.5, rect.width / 2)
        let left = rect.minX + inset, width = rect.width - 2 * inset
        let steps = max(2, Int((width / 30).rounded()))
        let reach: [CGFloat] = [0.9, -0.7, 1, -1, 0.6, -0.95, 0.8]
        let along: [CGFloat] = [0.1, -0.14, 0.06, 0.16, -0.1]
        var flat: [CGFloat] = []
        for i in 0...steps {
            let isEnd = i == 0 || i == steps
            let at = CGFloat(i) + (isEnd ? 0 : along[(i + turn) % 5])
            let side: CGFloat = (i + turn).isMultiple(of: 2) ? 1 : -1
            flat += [left + width * at / CGFloat(steps),
                     rect.midY + side * abs(reach[(i + turn) % 7]) * swing * (isEnd ? 0.4 : 1)]
        }
        let whole = Doodle.curve(flat)
        return end < 1 ? whole.trimmedPath(from: 0, to: end) : whole
    }
}

/// A reminder's ring as a pen goes round it once (2027-01-02, user's call): its
/// end runs a little past its start and misses it, which still reads as drawn
/// at 11 pt where a wobble does not. `turn` picks where the pen started.
struct HandLoop: Shape {
    var turn = 0

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let starts: [CGFloat] = [-1.9, -0.9, -2.6, -1.4]
        let start = starts[turn % 4], phase = CGFloat(turn % 5)
        var flat: [CGFloat] = []
        for i in 0...13 {
            let angle = start + CGFloat(i) * .pi / 6
            // Inward over the round, so the ends pass beside each other.
            let reach = radius * (0.97 - 0.022 * CGFloat(i) + 0.03 * cos(2 * angle + phase))
            flat += [rect.midX + cos(angle) * reach, rect.midY + sin(angle) * reach]
        }
        return Doodle.curve(flat)
    }
}

/// An event's upright bar as one stroke of the marker, leaning a hair.
struct HandBar: Shape {
    var turn = 0

    func path(in rect: CGRect) -> Path {
        let side: CGFloat = turn.isMultiple(of: 2) ? 1 : -1
        var path = Path()
        path.move(to: CGPoint(x: rect.midX + 0.7 * side, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.midX - 0.3 * side, y: rect.maxY),
                          control: CGPoint(x: rect.midX - 1.8 * side, y: rect.midY))
        return path
    }
}
