import Foundation

/// One floating "z": where it is (an offset from the creature's centre and from
/// the top of its frame), how big, how visible.
struct ZMark: Equatable {
    var x: CGFloat
    var y: CGFloat
    var size: CGFloat
    var opacity: CGFloat
}

/// The "z z z" above a sleeping creature (2026-12-16): three marks in a loop,
/// each starting small and faint low by the ear, floating up and out as it
/// grows, then fading away, with the next one a third of a loop behind so they
/// read as a stream. Pure, so the motion is tested without drawing.
enum CreatureSnore {
    static let period = 3.0
    static let count = 3

    /// The marks at `time`. `sleep` (0 awake to 1 asleep) fades them in over its
    /// last 40%, so none show until it is mostly asleep.
    static func marks(time: Double, sleep: CGFloat) -> [ZMark] {
        guard time.isFinite, let fade = fade(for: sleep) else { return [] }
        return (0..<count).map { index in
            let raw = time / period + Double(index) / Double(count)
            return mark(progress: CGFloat(raw - raw.rounded(.down)), fade: fade)
        }
    }

    /// Under Reduce Motion: one "z" holding still.
    static func stillMarks(sleep: CGFloat) -> [ZMark] {
        guard let fade = fade(for: sleep) else { return [] }
        return [mark(progress: 0.5, fade: fade)]
    }

    private static func fade(for sleep: CGFloat) -> CGFloat? {
        guard sleep.isFinite else { return nil }
        let fade = min(max((sleep - 0.6) / 0.4, 0), 1)
        return fade > 0 ? fade : nil
    }

    private static func mark(progress: CGFloat, fade: CGFloat) -> ZMark {
        ZMark(
            x: 7 + 4 * progress,
            y: 10 - 5.5 * progress,
            size: 4.5 + 3.5 * progress,
            opacity: 0.7 * CGFloat(sin(Double(progress) * .pi)) * fade
        )
    }
}
